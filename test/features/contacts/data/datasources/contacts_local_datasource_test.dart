import 'dart:io';

import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_database.dart';
import 'package:contacts_manager/features/contacts/data/datasources/local/contacts_local_datasource.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Contact _makeContact({
  required String localId,
  int? remoteId,
  required String firstName,
  String lastName = '',
  String email = '',
  String phone = '',
  SyncStatus syncStatus = SyncStatus.synced,
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    phone: phone,
    syncStatus: syncStatus,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late ContactsDatabase database;
  late ContactsLocalDataSourceImpl localDataSource;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    database = ContactsDatabase(NativeDatabase.memory());
    localDataSource = ContactsLocalDataSourceImpl(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('ContactsLocalDataSourceImpl', () {
    test('initializes empty database gracefully', () async {
      final contacts = await localDataSource.getContacts();
      final streamed = await localDataSource.watchContacts().first;

      expect(contacts, isEmpty);
      expect(streamed, isEmpty);
    });

    test('inserts and retrieves contacts by id and with pagination', () async {
      await localDataSource.insertContact(
        _makeContact(
          localId: 'remote_2',
          remoteId: 2,
          firstName: 'Charlie',
          lastName: 'Brown',
          email: 'charlie@example.com',
        ),
      );
      await localDataSource.insertContact(
        _makeContact(
          localId: 'remote_1',
          remoteId: 1,
          firstName: 'Alice',
          lastName: 'Adams',
          email: 'alice@example.com',
        ),
      );
      await localDataSource.insertContact(
        _makeContact(
          localId: 'remote_3',
          remoteId: 3,
          firstName: 'Bob',
          lastName: 'Clark',
          email: 'bob@example.com',
        ),
      );

      final byId = await localDataSource.getContactById('remote_1');
      expect(byId, isNotNull);
      expect(byId!.fullName, 'Alice Adams');

      final firstPage = await localDataSource.getContacts(limit: 2, offset: 0);
      final secondPage = await localDataSource.getContacts(limit: 2, offset: 2);

      expect(firstPage.map((c) => c.firstName), ['Alice', 'Bob']);
      expect(secondPage.map((c) => c.firstName), ['Charlie']);
    });

    test('updates an existing contact and emits change on stream', () async {
      final initial = _makeContact(
        localId: 'remote_1',
        remoteId: 1,
        firstName: 'Emily',
        lastName: 'Johnson',
        phone: '+1 555-0100',
      );
      await localDataSource.upsertContact(initial);

      final updated = initial.copyWith(
        firstName: 'Emilia',
        phone: '+1 555-9999',
        syncStatus: SyncStatus.pending,
        updatedAt: DateTime.utc(2026, 2, 1),
      );
      await localDataSource.updateContact(updated);

      final stored = await localDataSource.getContactById('remote_1');
      final watched = await localDataSource.watchContactById('remote_1').first;

      expect(stored!.firstName, 'Emilia');
      expect(stored.phone, '+1 555-9999');
      expect(stored.syncStatus, SyncStatus.pending);
      expect(watched!.firstName, 'Emilia');
    });

    test('deletes and soft-deletes contacts properly', () async {
      await localDataSource.insertContact(
        _makeContact(localId: 'local_1', firstName: 'Temp'),
      );
      await localDataSource.insertContact(
        _makeContact(localId: 'remote_1', remoteId: 1, firstName: 'Remote'),
      );

      await localDataSource.deleteContact('local_1');
      await localDataSource.softDeleteContact('remote_1');

      expect(await localDataSource.getContactById('local_1'), isNull);
      expect(await localDataSource.getContactById('remote_1'), isNull);
      expect(await localDataSource.getContacts(), isEmpty);
    });

    test(
      'searches contacts locally by first name, last name, full name, and email',
      () async {
        await localDataSource.upsertContact(
          _makeContact(
            localId: 'remote_1',
            remoteId: 1,
            firstName: 'Emily',
            lastName: 'Johnson',
            email: 'emily.j@company.com',
          ),
        );
        await localDataSource.upsertContact(
          _makeContact(
            localId: 'remote_2',
            remoteId: 2,
            firstName: 'Michael',
            lastName: 'Williams',
            email: 'mike@other.org',
          ),
        );

        final byFirst = await localDataSource.searchContacts('emi');
        final byFullName = await localDataSource.searchContacts(
          'emily johnson',
        );
        final byEmail = await localDataSource.searchContacts('other.org');

        expect(byFirst.map((c) => c.localId), ['remote_1']);
        expect(byFullName.map((c) => c.localId), ['remote_1']);
        expect(byEmail.map((c) => c.localId), ['remote_2']);
      },
    );

    test(
      'upsertRemoteContacts preserves unsynced local edits, offline-created, and soft-deleted contacts',
      () async {
        // Locally edited remote contact (pending sync)
        await localDataSource.upsertContact(
          _makeContact(
            localId: 'remote_1',
            remoteId: 1,
            firstName: 'EditedLocally',
            syncStatus: SyncStatus.pending,
          ),
        );
        // Offline-created contact
        await localDataSource.upsertContact(
          _makeContact(
            localId: 'local_offline_1',
            firstName: 'OfflineUser',
            syncStatus: SyncStatus.pending,
          ),
        );
        // Soft-deleted remote contact
        await localDataSource.upsertContact(
          _makeContact(
            localId: 'remote_2',
            remoteId: 2,
            firstName: 'DeletedRemote',
          ),
        );
        await localDataSource.softDeleteContact('remote_2');

        // Remote refresh arrives with stale server versions + a new user
        await localDataSource.upsertRemoteContacts([
          _makeContact(
            localId: 'remote_1',
            remoteId: 1,
            firstName: 'ServerStaleName',
          ),
          _makeContact(
            localId: 'remote_2',
            remoteId: 2,
            firstName: 'DeletedRemote',
          ),
          _makeContact(
            localId: 'remote_3',
            remoteId: 3,
            firstName: 'NewFromServer',
          ),
        ]);

        final all = await localDataSource.getContacts();
        expect(
          all.map((c) => c.localId),
          containsAll(['remote_1', 'local_offline_1', 'remote_3']),
        );
        expect(all.any((c) => c.localId == 'remote_2'), isFalse);

        final preservedEdit = await localDataSource.getContactById('remote_1');
        expect(preservedEdit!.firstName, 'EditedLocally');
        expect(preservedEdit.syncStatus, SyncStatus.pending);
      },
    );

    test('persists contacts across database close and reopen', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'contacts_db_test_',
      );
      final dbFile = File('${tempDir.path}/contacts_test.sqlite');

      try {
        final firstDb = ContactsDatabase(NativeDatabase(dbFile));
        final firstSource = ContactsLocalDataSourceImpl(firstDb);

        await firstSource.insertContact(
          _makeContact(
            localId: 'local_persist_1',
            firstName: 'Persistent',
            lastName: 'Contact',
            email: 'persist@example.com',
            syncStatus: SyncStatus.pending,
          ),
        );
        await firstDb.close();

        final reopenedDb = ContactsDatabase(NativeDatabase(dbFile));
        final reopenedSource = ContactsLocalDataSourceImpl(reopenedDb);

        final loaded = await reopenedSource.getContactById('local_persist_1');
        expect(loaded, isNotNull);
        expect(loaded!.fullName, 'Persistent Contact');
        expect(loaded.email, 'persist@example.com');
        expect(loaded.syncStatus, SyncStatus.pending);

        await reopenedDb.close();
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test(
      'handles long names, Unicode characters, and duplicate emails',
      () async {
        final longName = 'Alexandria ' * 10;
        await localDataSource.insertContact(
          _makeContact(
            localId: 'local_long',
            firstName: longName.trim(),
            lastName: "O'Connor-Smith",
            email: 'shared@example.com',
          ),
        );
        await localDataSource.insertContact(
          _makeContact(
            localId: 'local_unicode_1',
            firstName: 'José',
            lastName: 'Álvarez',
            email: 'shared@example.com',
          ),
        );
        await localDataSource.insertContact(
          _makeContact(
            localId: 'local_unicode_2',
            firstName: '山田',
            lastName: '太郎',
            email: 'yamada@example.jp',
          ),
        );

        final bySharedEmail = await localDataSource.searchContacts(
          'shared@example.com',
        );
        final byUnicode = await localDataSource.searchContacts('山田');
        final byApostrophe = await localDataSource.searchContacts("o'connor");

        expect(bySharedEmail.length, 2);
        expect(byUnicode.single.localId, 'local_unicode_2');
        expect(byApostrophe.single.localId, 'local_long');
      },
    );

    test(
      'handles long names, Unicode characters, and duplicate emails',
      () async {
        final longName = 'Alexandria ' * 10;
        await localDataSource.insertContact(
          _makeContact(
            localId: 'local_long',
            firstName: longName.trim(),
            lastName: "O'Connor-Smith",
            email: 'shared@example.com',
          ),
        );
        await localDataSource.insertContact(
          _makeContact(
            localId: 'local_unicode_1',
            firstName: 'José',
            lastName: 'Álvarez',
            email: 'shared@example.com',
          ),
        );
        await localDataSource.insertContact(
          _makeContact(
            localId: 'local_unicode_2',
            firstName: '山田',
            lastName: '太郎',
            email: 'yamada@example.jp',
          ),
        );

        final bySharedEmail = await localDataSource.searchContacts(
          'shared@example.com',
        );
        final byUnicode = await localDataSource.searchContacts('山田');
        final byApostrophe = await localDataSource.searchContacts("o'connor");

        expect(bySharedEmail.length, 2);
        expect(byUnicode.single.localId, 'local_unicode_2');
        expect(byApostrophe.single.localId, 'local_long');
      },
    );
  });
}
