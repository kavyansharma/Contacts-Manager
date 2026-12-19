import 'dart:convert';
import 'dart:io';

import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_database.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:contacts_manager/features/sync/data/sync_queue_local_datasource.dart';
import 'package:contacts_manager/features/sync/domain/sync_operation.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Contact _contact({
  required String localId,
  int? remoteId,
  String firstName = 'Emily',
  String lastName = 'Johnson',
  String email = 'emily@example.com',
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    syncStatus: SyncStatus.pending,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late ContactsDatabase database;
  late SyncQueueLocalDataSource queue;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    database = ContactsDatabase(NativeDatabase.memory());
    queue = SyncQueueLocalDataSource(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('SyncQueueLocalDataSource', () {
    test(
      'inserts and retrieves operations in chronological FIFO order',
      () async {
        final t1 = DateTime.utc(2026, 1, 1, 10, 0, 0);
        final t2 = DateTime.utc(2026, 1, 1, 10, 0, 1);
        final t3 = DateTime.utc(2026, 1, 1, 10, 0, 2);

        await queue.enqueueCreate(
          _contact(localId: 'local_1', firstName: 'First'),
          now: t1,
        );
        await queue.enqueueUpdate(
          _contact(localId: 'remote_2', remoteId: 2, firstName: 'Second'),
          now: t2,
        );
        await queue.enqueueDelete('remote_3', remoteId: 3, now: t3);

        final ops = await queue.getEligibleOperations(t3);
        expect(ops.length, 3);
        expect(ops.map((o) => o.contactLocalId), [
          'local_1',
          'remote_2',
          'remote_3',
        ]);
        expect(ops.map((o) => o.operationType), [
          SyncOperationType.create,
          SyncOperationType.update,
          SyncOperationType.delete,
        ]);
      },
    );

    test(
      'coalesces multiple offline updates for the same contact into one',
      () async {
        final base = _contact(
          localId: 'remote_1',
          remoteId: 1,
          firstName: 'Edit1',
        );
        await queue.enqueueUpdate(base);
        await queue.enqueueUpdate(base.copyWith(firstName: 'Edit2'));
        await queue.enqueueUpdate(base.copyWith(firstName: 'Edit3'));

        final ops = await queue.getAllOperations();
        expect(ops.length, 1);
        expect(ops.single.operationType, SyncOperationType.update);
        final payload =
            jsonDecode(ops.single.payloadJson) as Map<String, dynamic>;
        expect(payload['firstName'], 'Edit3');
      },
    );

    test(
      'coalesces offline create followed by edit into a single create',
      () async {
        final created = _contact(localId: 'local_1', firstName: 'Draft');
        await queue.enqueueCreate(created);
        await queue.enqueueUpdate(created.copyWith(firstName: 'FinalName'));

        final ops = await queue.getAllOperations();
        expect(ops.length, 1);
        expect(ops.single.operationType, SyncOperationType.create);
        final payload =
            jsonDecode(ops.single.payloadJson) as Map<String, dynamic>;
        expect(payload['firstName'], 'FinalName');
      },
    );

    test(
      'cancels queued create when offline-created contact is deleted before sync',
      () async {
        await queue.enqueueCreate(_contact(localId: 'local_1'));
        await queue.enqueueDelete('local_1', remoteId: null);

        final ops = await queue.getAllOperations();
        expect(ops, isEmpty);
      },
    );

    test(
      'replaces queued update with delete for remote-backed contact',
      () async {
        await queue.enqueueUpdate(
          _contact(localId: 'remote_5', remoteId: 5, firstName: 'Edited'),
        );
        await queue.enqueueDelete('remote_5', remoteId: 5);

        final ops = await queue.getAllOperations();
        expect(ops.length, 1);
        expect(ops.single.operationType, SyncOperationType.delete);
      },
    );

    test(
      'recovers operations stuck in processing state after app restart',
      () async {
        await queue.enqueueCreate(_contact(localId: 'local_crash'));
        final ops = await queue.getAllOperations();
        final claimed = await queue.claimOperationForProcessing(ops.single.id);
        expect(claimed, isTrue);

        // While processing, it is not eligible for another claim.
        expect(await queue.claimOperationForProcessing(ops.single.id), isFalse);
        expect(
          await queue.getEligibleOperations(DateTime.now().toUtc()),
          isEmpty,
        );

        // Simulate app restart recovery.
        final recovered = await queue.recoverStuckProcessingOperations();
        expect(recovered, 1);

        final eligible = await queue.getEligibleOperations(
          DateTime.now().toUtc(),
        );
        expect(eligible.length, 1);
        expect(eligible.single.contactLocalId, 'local_crash');
      },
    );

    test(
      'persists queued operations across database close and reopen',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'sync_queue_test_',
        );
        final dbFile = File('${tempDir.path}/sync_queue.sqlite');

        try {
          final db1 = ContactsDatabase(NativeDatabase(dbFile));
          final q1 = SyncQueueLocalDataSource(db1);
          await q1.enqueueCreate(_contact(localId: 'local_restart_1'));
          await db1.close();

          final db2 = ContactsDatabase(NativeDatabase(dbFile));
          final q2 = SyncQueueLocalDataSource(db2);
          final persisted = await q2.getAllOperations();
          expect(persisted.length, 1);
          expect(persisted.single.contactLocalId, 'local_restart_1');
          expect(persisted.single.operationType, SyncOperationType.create);
          await db2.close();
        } finally {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        }
      },
    );
  });
}
