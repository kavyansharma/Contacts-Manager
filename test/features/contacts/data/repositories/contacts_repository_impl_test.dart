import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:contacts_manager/features/contacts/data/models/user_dto.dart';
import 'package:contacts_manager/features/contacts/data/models/users_page_dto.dart';
import 'package:contacts_manager/features/contacts/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockContactsRemoteDataSource extends Mock
    implements ContactsRemoteDataSource {}

void main() {
  late MockContactsRemoteDataSource mockRemote;
  late ContactsDatabase database;
  late ContactsLocalDataSourceImpl localDataSource;
  late ContactsRepositoryImpl repository;

  setUp(() {
    mockRemote = MockContactsRemoteDataSource();
    database = ContactsDatabase(NativeDatabase.memory());
    localDataSource = ContactsLocalDataSourceImpl(database);
    repository = ContactsRepositoryImpl(
      remoteDataSource: mockRemote,
      localDataSource: localDataSource,
    );
  });

  tearDown(() async {
    await database.close();
  });

  group('ContactsRepositoryImpl (SQLite-backed)', () {
    test(
      'fetchRemotePage saves users to SQLite and emits them via watchContacts',
      () async {
        when(() => mockRemote.fetchUsers(limit: 20, skip: 0)).thenAnswer(
          (_) async => const UsersPageDto(
            users: [
              UserDto(id: 1, firstName: 'Emily', lastName: 'Johnson'),
              UserDto(id: 2, firstName: 'Michael', lastName: 'Williams'),
            ],
            total: 40,
            skip: 0,
            limit: 20,
          ),
        );

        final result = await repository.fetchRemotePage(limit: 20, skip: 0);
        final contacts = await repository.watchContacts().first;

        expect(result.fetchedCount, 2);
        expect(result.total, 40);
        expect(result.hasMore, isTrue);
        expect(contacts.length, 2);
        expect(contacts.first.fullName, 'Emily Johnson');
        verify(() => mockRemote.fetchUsers(limit: 20, skip: 0)).called(1);
      },
    );

    test(
      'searchRemote persists matches and filters watched SQLite stream',
      () async {
        when(() => mockRemote.searchUsers('Emily')).thenAnswer(
          (_) async => const UsersPageDto(
            users: [
              UserDto(
                id: 1,
                firstName: 'Emily',
                lastName: 'Johnson',
                email: 'emily@example.com',
              ),
            ],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );

        await repository.searchRemote('Emily');
        final filtered = await repository.watchContacts(query: 'emily').first;

        expect(filtered.length, 1);
        expect(filtered.single.email, 'emily@example.com');
      },
    );

    test(
      'getContactById returns cached SQLite contact without calling API',
      () async {
        await repository.createContact(
          Contact(
            localId: 'local_1',
            firstName: 'Offline',
            lastName: 'User',
            email: 'offline@example.com',
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        );

        final contact = await repository.getContactById('local_1');

        expect(contact, isNotNull);
        expect(contact!.fullName, 'Offline User');
        expect(contact.syncStatus, SyncStatus.pending);
        verifyNever(() => mockRemote.fetchUserById(any()));
      },
    );

    test(
      'getContactById falls back to remote when missing locally and caches it',
      () async {
        when(() => mockRemote.fetchUserById(5)).thenAnswer(
          (_) async =>
              const UserDto(id: 5, firstName: 'Emma', lastName: 'Miller'),
        );

        final contact = await repository.getContactById('remote_5');
        final cached = await localDataSource.getContactById('remote_5');

        expect(contact, isNotNull);
        expect(contact!.fullName, 'Emma Miller');
        expect(cached, isNotNull);
        verify(() => mockRemote.fetchUserById(5)).called(1);
      },
    );

    test(
      'serves cached SQLite contacts and local search when remote API fails',
      () async {
        when(() => mockRemote.fetchUsers(limit: 20, skip: 0)).thenAnswer(
          (_) async => const UsersPageDto(
            users: [
              UserDto(
                id: 1,
                firstName: 'Emily',
                lastName: 'Johnson',
                email: 'emily@example.com',
              ),
            ],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );
        await repository.fetchRemotePage(limit: 20, skip: 0);

        // Simulate going offline
        when(
          () => mockRemote.fetchUsers(limit: 20, skip: 0),
        ).thenThrow(const NetworkException('No internet connection.'));

        try {
          await repository.fetchRemotePage(limit: 20, skip: 0);
          fail('Expected NetworkException to be thrown');
        } catch (error) {
          expect(error, isA<NetworkException>());
          expect(failureFromException(error), isA<NetworkFailure>());
        }

        // Cached SQLite data remains intact and searchable offline
        final cached = await repository.watchContacts().first;
        final searchMatches = await repository
            .watchContacts(query: 'emily')
            .first;

        expect(cached.length, 1);
        expect(cached.single.fullName, 'Emily Johnson');
        expect(searchMatches.length, 1);
      },
    );

    test(
      'preserves locally created and modified contacts during remote refresh',
      () async {
        // Seed remote contact then edit it locally
        when(() => mockRemote.fetchUsers(limit: 20, skip: 0)).thenAnswer(
          (_) async => const UsersPageDto(
            users: [UserDto(id: 1, firstName: 'Original', lastName: 'Name')],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );
        await repository.fetchRemotePage(limit: 20, skip: 0);

        final original = (await repository.getContactById('remote_1'))!;
        await repository.updateContact(
          original.copyWith(firstName: 'LocalEdit'),
        );

        await repository.createContact(
          Contact(
            localId: 'local_new_1',
            firstName: 'CreatedOffline',
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        );

        // Refresh from remote again
        await repository.fetchRemotePage(limit: 20, skip: 0);

        final all = await repository.watchContacts().first;
        expect(all.length, 2);
        expect(
          all.firstWhere((c) => c.localId == 'remote_1').firstName,
          'LocalEdit',
        );
        expect(all.any((c) => c.localId == 'local_new_1'), isTrue);
      },
    );

    test('handles empty database gracefully when launching offline', () async {
      when(
        () => mockRemote.fetchUsers(limit: 20, skip: 0),
      ).thenThrow(const NetworkException('Offline'));

      await expectLater(
        () => repository.fetchRemotePage(limit: 20, skip: 0),
        throwsA(isA<NetworkException>()),
      );

      final contacts = await repository.watchContacts().first;
      expect(contacts, isEmpty);
    });
  });
}
