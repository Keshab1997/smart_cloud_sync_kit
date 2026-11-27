enum ConflictStrategy {
  lastWriteWins,
  preferLocal,
  preferRemote,
}

class CloudSyncRecord {
  final String collection;
  final String recordId;
  final Map<String, dynamic> payload;
  final DateTime updatedAtUtc;
  final int hlcCounter;
  final bool deleted;

  const CloudSyncRecord({
    required this.collection,
    required this.recordId,
    required this.payload,
    required this.updatedAtUtc,
    this.hlcCounter = 0,
    this.deleted = false,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'c': collection,
        'id': recordId,
        'p': payload,
        'ts': updatedAtUtc.toUtc().toIso8601String(),
        'hlc': hlcCounter,
        'del': deleted,
      };

  factory CloudSyncRecord.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['p'];
    return CloudSyncRecord(
      collection: json['c'] as String? ?? '',
      recordId: json['id'] as String? ?? '',
      payload:
          rawPayload is Map<String, dynamic> ? rawPayload : <String, dynamic>{},
      updatedAtUtc: DateTime.tryParse(json['ts'] as String? ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      hlcCounter: json['hlc'] as int? ?? 0,
      deleted: json['del'] as bool? ?? false,
    );
  }
}

class OutboxEntry {
  final CloudSyncRecord record;
  final int attempts;
  final DateTime? nextRetryAtUtc;
  final String? lastError;

  const OutboxEntry({
    required this.record,
    this.attempts = 0,
    this.nextRetryAtUtc,
    this.lastError,
  });

  String get compositeKey => '${record.collection}::${record.recordId}';

  OutboxEntry copyWith({
    CloudSyncRecord? record,
    int? attempts,
    DateTime? nextRetryAtUtc,
    String? lastError,
  }) =>
      OutboxEntry(
        record: record ?? this.record,
        attempts: attempts ?? this.attempts,
        nextRetryAtUtc: nextRetryAtUtc ?? this.nextRetryAtUtc,
        lastError: lastError ?? this.lastError,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'rec': record.toJson(),
        'att': attempts,
        if (nextRetryAtUtc != null)
          'retryAt': nextRetryAtUtc!.toUtc().toIso8601String(),
        if (lastError != null) 'err': lastError,
      };

  factory OutboxEntry.fromJson(Map<String, dynamic> json) {
    final recMap = json['rec'] as Map<String, dynamic>? ?? <String, dynamic>{};
    final retryRaw = json['retryAt'] as String?;
    return OutboxEntry(
      record: CloudSyncRecord.fromJson(recMap),
      attempts: json['att'] as int? ?? 0,
      nextRetryAtUtc:
          retryRaw == null ? null : DateTime.tryParse(retryRaw)?.toUtc(),
      lastError: json['err'] as String?,
    );
  }
}

class CloudConflictResolver {
  static CloudSyncRecord resolve({
    required CloudSyncRecord local,
    required CloudSyncRecord remote,
    ConflictStrategy strategy = ConflictStrategy.lastWriteWins,
  }) {
    switch (strategy) {
      case ConflictStrategy.preferLocal:
        return local;
      case ConflictStrategy.preferRemote:
        return remote;
      case ConflictStrategy.lastWriteWins:
        final cmp = remote.updatedAtUtc.compareTo(local.updatedAtUtc);
        if (cmp > 0) return remote;
        if (cmp < 0) return local;
        return remote.hlcCounter >= local.hlcCounter ? remote : local;
    }
  }
}
