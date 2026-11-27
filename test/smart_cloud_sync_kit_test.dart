import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_cloud_sync_kit/smart_cloud_sync_kit.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('Outbox compacts repeated edits and syncs once online', () async {
    final remote = InMemoryCloudAdapter()..simulateOffline = true;
    final sync = await SmartCloudSyncController.create(adapter: remote);

    // 3 rapid offline edits to the same record collapse into 1 outbox entry!
    await sync.enqueueUpsert(
      collection: 'khata',
      recordId: 'tx_1',
      payload: {'amount': 100},
    );
    await sync.enqueueUpsert(
      collection: 'khata',
      recordId: 'tx_1',
      payload: {'amount': 250},
    );
    await sync.enqueueUpsert(
      collection: 'khata',
      recordId: 'tx_1',
      payload: {'amount': 500},
    );
    expect(sync.pendingCount, 1);

    // Fails gracefully while offline with exponential backoff.
    expect(await sync.flushOutbox(), isFalse);
    expect(sync.pendingCount, 1);

    // Comes back online -> flushes cleanly!
    remote.simulateOffline = false;
    expect(await sync.flushOutbox(ignoreBackoff: true), isTrue);
    expect(sync.pendingCount, 0);
    expect(remote.pushCallCount, 1);
    expect(remote.allStoredRecords.single.payload['amount'], 500);
  });

  testWidgets('Bangla CloudSyncStatusPill updates from pending to synced',
      (tester) async {
    final remote = InMemoryCloudAdapter();
    final sync = await SmartCloudSyncController.create(adapter: remote);
    await sync.enqueueUpsert(
      collection: 'notes',
      recordId: 'n1',
      payload: {'title': 'বাজার'},
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CloudSyncStatusPill(
            controller: sync,
            strings: const CloudSyncStrings.bn(),
          ),
        ),
      ),
    );

    expect(find.text('১টি পরিবর্তন অফলাইনে অপেক্ষমাণ'), findsOneWidget);

    await tester.tap(find.byType(CloudSyncStatusPill));
    await tester.pumpAndSettle();
    expect(find.text('ক্লাউডে সিঙ্ক হয়েছে'), findsOneWidget);
  });
}
