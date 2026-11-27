import 'cloud_sync_models.dart';

abstract class CloudRemoteAdapter {
  Future<void> pushBatch(List<CloudSyncRecord> records);

  Future<List<CloudSyncRecord>> pullChanges({
    required String collection,
    DateTime? sinceUtc,
  });
}

class CallbackCloudAdapter implements CloudRemoteAdapter {
  final Future<void> Function(List<CloudSyncRecord> records) onPushBatch;
  final Future<List<CloudSyncRecord>> Function(
    String collection,
    DateTime? sinceUtc,
  ) onPullChanges;

  const CallbackCloudAdapter({
    required this.onPushBatch,
    required this.onPullChanges,
  });

  @override
  Future<void> pushBatch(List<CloudSyncRecord> records) => onPushBatch(records);

  @override
  Future<List<CloudSyncRecord>> pullChanges({
    required String collection,
    DateTime? sinceUtc,
  }) =>
      onPullChanges(collection, sinceUtc);
}

class InMemoryCloudAdapter implements CloudRemoteAdapter {
  final Map<String, CloudSyncRecord> _remoteStore = <String, CloudSyncRecord>{};
  bool simulateOffline = false;
  int pushCallCount = 0;

  List<CloudSyncRecord> get allStoredRecords =>
      _remoteStore.values.toList(growable: false);

  @override
  Future<void> pushBatch(List<CloudSyncRecord> records) async {
    if (simulateOffline) {
      throw StateError('Simulated offline network error');
    }
    pushCallCount += 1;
    for (final rec in records) {
      final key = '${rec.collection}::${rec.recordId}';
      final existing = _remoteStore[key];
      if (existing == null) {
        _remoteStore[key] = rec;
      } else {
        _remoteStore[key] = CloudConflictResolver.resolve(
          local: existing,
          remote: rec,
        );
      }
    }
  }

  @override
  Future<List<CloudSyncRecord>> pullChanges({
    required String collection,
    DateTime? sinceUtc,
  }) async {
    if (simulateOffline) {
      throw StateError('Simulated offline network error');
    }
    return _remoteStore.values.where((rec) {
      if (rec.collection != collection) return false;
      if (sinceUtc == null) return true;
      return rec.updatedAtUtc.isAfter(sinceUtc);
    }).toList(growable: false);
  }
}
