import 'dart:async';

import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/models/user_dto.dart';
import 'package:contacts_manager/features/contacts/data/models/users_page_dto.dart';
import 'package:contacts_manager/features/contacts/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:contacts_manager/features/sync/data/backoff_policy.dart';
import 'package:contacts_manager/features/sync/data/sync_queue_local_datasource.dart';
import 'package:contacts_manager/features/sync/data/sync_worker.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockContactsRemoteDataSource extends Mock
    implements ContactsRemoteDataSource {}

class MockConnectivityService extends Mock implements ConnectivityService {}

Contact _contact({
  required String localId,
  int? remoteId,
  String firstName = 'Emily',
  String lastName = 'Johnson',
  String email = 'emily@example.com',
  SyncStatus syncStatus = SyncStatus.pending,
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    syncStatus: syncStatus,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late ContactsDatabase database;
  late ContactsLocalDataSourceImpl localDataSource;
  late SyncQueueLocalDataSource queueDataSource;
  late MockContactsRemoteDataSource mockRemote;
  late MockConnectivityService mockConnectivity;
  late StreamController<bool> connectivityController;
  late DateTime currentTime;
  late SyncWorker worker;
  late ContactsRepositoryImpl repository;

  setUp(() {
    currentTime = DateTime.utc(2026, 1, 1, 12, 0, 0);
    database = ContactsDatabase(NativeDatabase.memory());
    localDataSource = ContactsLocalDataSourceImpl(database);
    queueDataSource = SyncQueueLocalDataSource(database);
    mockRemote = MockContactsRemoteDataSource();
    mockConnectivity = MockConnectivityService();
    connectivityController = StreamController<bool>.broadcast();

    when(() => mockConnectivity.isConnected).thenAnswer((_) async => true);
    when(
      () => mockConnectivity.onConnectivityChanged,
    ).thenAnswer((_) => connectivityController.stream);

    worker = SyncWorker(
      queueDataSource: queueDataSource,
      localDataSource: localDataSource,
      remoteDataSource: mockRemote,
      connectivityService: mockConnectivity,
      backoffPolicy: const ExponentialBackoffPolicy(
        initialDelay: Duration(seconds: 2),
        maxDelay: Duration(seconds: 30),
        maxRetries: 3,
      ),
      clock: () => currentTime,
    );

    repository = ContactsRepositoryImpl(
      remoteDataSource: mockRemote,
      localDataSource: localDataSource,
      syncQueueDataSource: queueDataSource,
    );
  });

  tearDown(() async {
    worker.dispose();
    await connectivityController.close();
    await database.close();
  });

  group('SyncWorker & End-to-End Offline CRUD Sync', () {
    test(
      'synchronizes create operation and marks contact synced with remoteId',
      () async {
        when(() => mockRemote.createUser(any())).thenAnswer(
          (_) async =>
              const UserDto(id: 209, firstName: 'Ada', lastName: 'Lovelace'),
        );

        await repository.createContact(
          _contact(
            localId: 'local_ada',
            firstName: 'Ada',
            lastName: 'Lovelace',
          ),
        );
        expect(
          (await localDataSource.getContactById('local_ada'))!.syncStatus,
          SyncStatus.pending,
        );

        await worker.processQueue();

        final synced = await localDataSource.getContactById('local_ada');
        expect(synced!.syncStatus, SyncStatus.synced);
        expect(synced.remoteId, 209);
        expect(await queueDataSource.getAllOperations(), isEmpty);
        verify(() => mockRemote.createUser(any())).called(1);
      },
    );

    test('synchronizes update operation and marks contact synced', () async {
      await localDataSource.upsertContact(
        _contact(
          localId: 'remote_1',
          remoteId: 1,
          firstName: 'Emily',
          syncStatus: SyncStatus.synced,
        ),
      );
      when(
        () => mockRemote.updateUser(1, any()),
      ).thenAnswer((_) async => const UserDto(id: 1, firstName: 'Emilia'));

      await repository.updateContact(
        _contact(localId: 'remote_1', remoteId: 1, firstName: 'Emilia'),
      );
      await worker.processQueue();

      final stored = await localDataSource.getContactById('remote_1');
      expect(stored!.firstName, 'Emilia');
      expect(stored.syncStatus, SyncStatus.synced);
      expect(await queueDataSource.getAllOperations(), isEmpty);
      verify(() => mockRemote.updateUser(1, any())).called(1);
    });

    test(
      'synchronizes delete and prevents resurrection on subsequent remote refresh',
      () async {
        await localDataSource.upsertContact(
          _contact(
            localId: 'remote_10',
            remoteId: 10,
            firstName: 'DeleteMe',
            syncStatus: SyncStatus.synced,
          ),
        );
        when(() => mockRemote.deleteUser(10)).thenAnswer((_) async {});
        when(() => mockRemote.fetchUsers(limit: 20, skip: 0)).thenAnswer(
          (_) async => const UsersPageDto(
            users: [UserDto(id: 10, firstName: 'DeleteMe')],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );

        await repository.deleteContact('remote_10');
        // Immediately hidden from UI reads
        expect(await localDataSource.getContactById('remote_10'), isNull);

        await worker.processQueue();
        verify(() => mockRemote.deleteUser(10)).called(1);
        expect(await queueDataSource.getAllOperations(), isEmpty);

        // Even though DummyJSON still returns user 10 on refresh, it must NOT resurrect!
        await repository.fetchRemotePage(limit: 20, skip: 0);
        expect(await localDataSource.getContactById('remote_10'), isNull);
        expect(await localDataSource.getContacts(), isEmpty);
      },
    );

    test(
      'keeps offline operations pending and auto-syncs when connectivity returns',
      () async {
        var online = false;
        when(
          () => mockConnectivity.isConnected,
        ).thenAnswer((_) async => online);
        when(() => mockRemote.createUser(any())).thenAnswer(
          (_) async => const UserDto(id: 300, firstName: 'OfflineCreated'),
        );

        worker.startListening();

        await repository.createContact(
          _contact(localId: 'local_off', firstName: 'OfflineCreated'),
        );
        await worker.processQueue();

        // Still pending while offline, zero remote calls made.
        verifyNever(() => mockRemote.createUser(any()));
        expect(
          (await localDataSource.getContactById('local_off'))!.syncStatus,
          SyncStatus.pending,
        );

        // Connectivity returns -> automatic sync drains the queue.
        online = true;
        connectivityController.add(true);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        verify(() => mockRemote.createUser(any())).called(1);
        final synced = await localDataSource.getContactById('local_off');
        expect(synced!.syncStatus, SyncStatus.synced);
        expect(await queueDataSource.getAllOperations(), isEmpty);
      },
    );

    test(
      'schedules exponential backoff on network failure and marks failed after retry limit',
      () async {
        when(
          () => mockRemote.createUser(any()),
        ).thenThrow(const NetworkException('Connection dropped'));

        await repository.createContact(
          _contact(localId: 'local_retry', firstName: 'RetryMe'),
        );

        // Attempt 1 fails -> retryCount=1, nextRetryAt = +2s, contact still pending
        await worker.processQueue();
        var ops = await queueDataSource.getAllOperations();
        expect(ops.single.retryCount, 1);
        expect(
          ops.single.nextRetryAt,
          currentTime.add(const Duration(seconds: 2)),
        );
        expect(
          (await localDataSource.getContactById('local_retry'))!.syncStatus,
          SyncStatus.pending,
        );

        // Calling before nextRetryAt does not retry early
        currentTime = currentTime.add(const Duration(seconds: 1));
        await worker.processQueue();
        verify(() => mockRemote.createUser(any())).called(1);

        // Attempt 2 fails at +2s -> retryCount=2, nextRetryAt = +4s
        currentTime = currentTime.add(const Duration(seconds: 1));
        await worker.processQueue();
        ops = await queueDataSource.getAllOperations();
        expect(ops.single.retryCount, 2);
        expect(
          ops.single.nextRetryAt,
          currentTime.add(const Duration(seconds: 4)),
        );

        // Attempt 3 fails at +4s -> retryCount=3, nextRetryAt = +8s
        currentTime = currentTime.add(const Duration(seconds: 4));
        await worker.processQueue();
        ops = await queueDataSource.getAllOperations();
        expect(ops.single.retryCount, 3);
        expect(
          ops.single.nextRetryAt,
          currentTime.add(const Duration(seconds: 8)),
        );

        // Attempt 4 exceeds maxRetries (3) -> permanently marked failed!
        currentTime = currentTime.add(const Duration(seconds: 8));
        await worker.processQueue();
        expect(
          (await localDataSource.getContactById('local_retry'))!.syncStatus,
          SyncStatus.failed,
        );

        // Manual retry after server recovers succeeds!
        when(
          () => mockRemote.createUser(any()),
        ).thenAnswer((_) async => const UserDto(id: 301, firstName: 'RetryMe'));
        await worker.retryFailedOperations();
        expect(
          (await localDataSource.getContactById('local_retry'))!.syncStatus,
          SyncStatus.synced,
        );
        expect(await queueDataSource.getAllOperations(), isEmpty);
      },
    );

    test(
      'marks permanent validation/4xx errors failed immediately without retrying',
      () async {
        when(
          () => mockRemote.createUser(any()),
        ).thenThrow(const ServerException('Invalid payload', statusCode: 400));

        await repository.createContact(
          _contact(localId: 'local_perm', firstName: 'BadData'),
        );
        await worker.processQueue();

        final contact = await localDataSource.getContactById('local_perm');
        expect(contact!.syncStatus, SyncStatus.failed);

        // Subsequent automatic processQueue calls do NOT retry permanent failures.
        currentTime = currentTime.add(const Duration(hours: 1));
        await worker.processQueue();
        verify(() => mockRemote.createUser(any())).called(1);
      },
    );

    test(
      'prevents duplicate concurrent workers from double-executing operations',
      () async {
        final completer = Completer<UserDto>();
        when(
          () => mockRemote.createUser(any()),
        ).thenAnswer((_) => completer.future);

        await repository.createContact(
          _contact(localId: 'local_single', firstName: 'SingleFlight'),
        );

        final run1 = worker.processQueue();
        final run2 = worker.processQueue();
        await Future<void>.delayed(Duration.zero);

        completer.complete(const UserDto(id: 400, firstName: 'SingleFlight'));
        await Future.wait([run1, run2]);

        verify(() => mockRemote.createUser(any())).called(1);
        expect(await queueDataSource.getAllOperations(), isEmpty);
      },
    );

    test(
      'recovers interrupted processing operation on fresh worker after app restart',
      () async {
        await localDataSource.upsertContact(
          _contact(localId: 'local_interrupted', firstName: 'Interrupted'),
        );
        await queueDataSource.enqueueCreate(
          _contact(localId: 'local_interrupted', firstName: 'Interrupted'),
        );
        final ops = await queueDataSource.getAllOperations();
        await queueDataSource.claimOperationForProcessing(ops.single.id);

        // Simulate app restart with a brand new SyncWorker instance.
        when(() => mockRemote.createUser(any())).thenAnswer(
          (_) async => const UserDto(id: 500, firstName: 'Interrupted'),
        );
        final restartedWorker = SyncWorker(
          queueDataSource: queueDataSource,
          localDataSource: localDataSource,
          remoteDataSource: mockRemote,
          connectivityService: mockConnectivity,
          clock: () => currentTime,
        );
        addTearDown(restartedWorker.dispose);

        await restartedWorker.processQueue();

        verify(() => mockRemote.createUser(any())).called(1);
        expect(
          (await localDataSource.getContactById(
            'local_interrupted',
          ))!.syncStatus,
          SyncStatus.synced,
        );
        expect(await queueDataSource.getAllOperations(), isEmpty);
      },
    );

    test(
      'watchSyncSummary streams pending count and clears after sync',
      () async {
        when(() => mockRemote.createUser(any())).thenAnswer(
          (_) async => const UserDto(id: 600, firstName: 'Streamed'),
        );

        final summaries = <int>[];
        final sub = worker.watchSyncSummary().listen(
          (summary) => summaries.add(summary.pendingCount),
        );
        addTearDown(sub.cancel);

        await repository.createContact(
          _contact(localId: 'local_sum', firstName: 'Streamed'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(summaries, contains(1));

        await worker.processQueue();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(summaries.last, 0);
      },
    );
  });
}
