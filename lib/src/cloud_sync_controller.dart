import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_sync_adapter.dart';
import 'cloud_sync_models.dart';

class SmartCloudSyncController extends ChangeNotifier {
  static const String _kOutboxPrefsKey = 'smart_cloud_sync.outbox_v1';
  static const String _kCursorsPrefsKey = 'smart_cloud_sync.cursors_v1';
  static const String _kLastSyncedPrefsKey = 'smart_cloud_sync.last_synced_v1';

  final SharedPreferences _prefs;
  final CloudRemoteAdapter adapter;
  final ConflictStrategy conflictStrategy;
  final int batchSize;
  final int maxAttemptsBeforeDeadLetter;
  final DateTime Function() _now;

  final List<OutboxEntry> _outbox = <OutboxEntry>[];
  final Map<String, DateTime> _cursors = <String, DateTime>{};
  DateTime? _lastSyncedAt;
  bool _isSyncing = false;
  String? _lastError;
  int _hlcSequence = 0;

  SmartCloudSyncController._({
    required SharedPreferences prefs,
    required this.adapter,
    required this.conflictStrategy,
    required this.batchSize,
    required this.maxAttemptsBeforeDeadLetter,
    required DateTime Function() now,
  })  : _prefs = prefs,
        _now = now {
    _loadPersistedState();
  }

  static Future<SmartCloudSyncController> create({
    required CloudRemoteAdapter adapter,
    SharedPreferences? prefs,
    ConflictStrategy conflictStrategy = ConflictStrategy.lastWriteWins,
    int batchSize = 50,
    int maxAttemptsBeforeDeadLetter = 6,
    DateTime Function()? now,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    return SmartCloudSyncController._(
      prefs: p,
      adapter: adapter,
      conflictStrategy: conflictStrategy,
      batchSize: batchSize < 1 ? 1 : batchSize,
      maxAttemptsBeforeDeadLetter:
          maxAttemptsBeforeDeadLetter < 1 ? 1 : maxAttemptsBeforeDeadLetter,
      now: now ?? DateTime.now,
    );
  }

  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  int get pendingCount => _outbox.length;
  int get deadLetterCount =>
      _outbox.where((e) => e.attempts >= maxAttemptsBeforeDeadLetter).length;
  List<OutboxEntry> get outboxEntries => List.unmodifiable(_outbox);

  void _loadPersistedState() {
    final rawOutbox = _prefs.getString(_kOutboxPrefsKey);
    if (rawOutbox != null && rawOutbox.isNotEmpty) {
      try {
        final list = jsonDecode(rawOutbox) as List<dynamic>;
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            _outbox.add(OutboxEntry.fromJson(item));
          }
        }
      } catch (_) {}
    }

    final rawCursors = _prefs.getString(_kCursorsPrefsKey);
    if (rawCursors != null && rawCursors.isNotEmpty) {
      try {
        final map = jsonDecode(rawCursors) as Map<String, dynamic>;
        for (final e in map.entries) {
          final parsed = DateTime.tryParse(e.value.toString())?.toUtc();
          if (parsed != null) {
            _cursors[e.key] = parsed;
          }
        }
      } catch (_) {}
    }

    final lastRaw = _prefs.getString(_kLastSyncedPrefsKey);
    _lastSyncedAt =
        lastRaw == null ? null : DateTime.tryParse(lastRaw)?.toUtc();
  }

  Future<void> _persistOutbox() => _prefs.setString(
        _kOutboxPrefsKey,
        jsonEncode(_outbox.map((e) => e.toJson()).toList(growable: false)),
      );

  Future<void> _persistCursors() => _prefs.setString(
        _kCursorsPrefsKey,
        jsonEncode(
          _cursors.map((k, v) => MapEntry(k, v.toUtc().toIso8601String())),
        ),
      );

  int _nextHlc() {
    _hlcSequence += 1;
    return _hlcSequence;
  }

  /// Smart outbox compaction: repeated offline edits to the same
  /// `(collection, recordId)` collapse into one latest entry!
  Future<void> enqueueUpsert({
    required String collection,
    required String recordId,
    required Map<String, dynamic> payload,
  }) async {
    final record = CloudSyncRecord(
      collection: collection,
      recordId: recordId,
      payload: Map<String, dynamic>.from(payload),
      updatedAtUtc: _now().toUtc(),
      hlcCounter: _nextHlc(),
      deleted: false,
    );
    _upsertIntoOutbox(OutboxEntry(record: record));
    await _persistOutbox();
    notifyListeners();
  }

  Future<void> enqueueDelete({
    required String collection,
    required String recordId,
  }) async {
    final record = CloudSyncRecord(
      collection: collection,
      recordId: recordId,
      payload: const <String, dynamic>{},
      updatedAtUtc: _now().toUtc(),
      hlcCounter: _nextHlc(),
      deleted: true,
    );
    _upsertIntoOutbox(OutboxEntry(record: record));
    await _persistOutbox();
    notifyListeners();
  }

  void _upsertIntoOutbox(OutboxEntry entry) {
    final idx = _outbox
        .indexWhere((existing) => existing.compositeKey == entry.compositeKey);
    if (idx >= 0) {
      _outbox[idx] = entry;
    } else {
      _outbox.add(entry);
    }
  }

  Future<bool> flushOutbox({bool ignoreBackoff = false}) async {
    if (_isSyncing) return false;
    final nowUtc = _now().toUtc();
    final eligible = _outbox.where((e) {
      if (e.attempts >= maxAttemptsBeforeDeadLetter) return false;
      if (ignoreBackoff || e.nextRetryAtUtc == null) return true;
      return !e.nextRetryAtUtc!.isAfter(nowUtc);
    }).toList(growable: false);

    if (eligible.isEmpty) {
      return _outbox.isEmpty;
    }

    _isSyncing = true;
    _lastError = null;
    notifyListeners();

    try {
      for (var i = 0; i < eligible.length; i += batchSize) {
        final end = math.min(i + batchSize, eligible.length);
        final chunk = eligible.sublist(i, end);
        await adapter.pushBatch(
          chunk.map((e) => e.record).toList(growable: false),
        );
        final pushedKeys = chunk.map((e) => e.compositeKey).toSet();
        _outbox.removeWhere((e) => pushedKeys.contains(e.compositeKey));
        await _persistOutbox();
      }
      _lastSyncedAt = _now().toUtc();
      await _prefs.setString(
        _kLastSyncedPrefsKey,
        _lastSyncedAt!.toIso8601String(),
      );
      _isSyncing = false;
      notifyListeners();
      return true;
    } catch (err) {
      final errMsg = err.toString();
      _lastError = errMsg;
      for (var i = 0; i < _outbox.length; i++) {
        final cur = _outbox[i];
        final nextAttempts = cur.attempts + 1;
        final delaySec = math.min(300, 1 << math.min(nextAttempts, 8));
        _outbox[i] = cur.copyWith(
          attempts: nextAttempts,
          nextRetryAtUtc: _now().toUtc().add(Duration(seconds: delaySec)),
          lastError: errMsg,
        );
      }
      await _persistOutbox();
      _isSyncing = false;
      notifyListeners();
      return false;
    }
  }

  Future<int> pullChanges({
    required String collection,
    required Future<void> Function(CloudSyncRecord winningRecord) onApplyRecord,
    CloudSyncRecord? Function(String recordId)? readLocalRecord,
  }) async {
    final since = _cursors[collection];
    final remoteChanges = await adapter.pullChanges(
      collection: collection,
      sinceUtc: since,
    );
    DateTime? maxSeen = since;
    var applied = 0;

    for (final remote in remoteChanges) {
      final local = readLocalRecord?.call(remote.recordId);
      final winner = local == null
          ? remote
          : CloudConflictResolver.resolve(
              local: local,
              remote: remote,
              strategy: conflictStrategy,
            );
      await onApplyRecord(winner);
      applied += 1;
      if (maxSeen == null || remote.updatedAtUtc.isAfter(maxSeen)) {
        maxSeen = remote.updatedAtUtc;
      }
    }

    if (maxSeen != null) {
      _cursors[collection] = maxSeen;
      await _persistCursors();
    }
    _lastSyncedAt = _now().toUtc();
    await _prefs.setString(
      _kLastSyncedPrefsKey,
      _lastSyncedAt!.toIso8601String(),
    );
    notifyListeners();
    return applied;
  }

  Future<void> retryDeadLetters() async {
    for (var i = 0; i < _outbox.length; i++) {
      _outbox[i] = OutboxEntry(record: _outbox[i].record);
    }
    await _persistOutbox();
    await flushOutbox(ignoreBackoff: true);
  }
}
