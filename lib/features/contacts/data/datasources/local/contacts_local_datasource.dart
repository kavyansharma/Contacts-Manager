import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/errors/exceptions.dart';
import '../../../domain/entities/contact.dart';
import '../../../domain/entities/sync_status.dart';
import 'contacts_database.dart';

/// Contract for local SQLite contact persistence operations.
abstract interface class ContactsLocalDataSource {
  /// Inserts a new contact into SQLite.
  Future<void> insertContact(Contact contact);

  /// Inserts or updates a contact in SQLite.
  Future<void> upsertContact(Contact contact);

  /// Merges remote contacts into SQLite while preserving any unsynced local
  /// modifications, offline-created contacts, and soft-deleted records.
  Future<void> upsertRemoteContacts(List<Contact> contacts);

  /// Retrieves active (non-deleted) contacts with optional pagination.
  Future<List<Contact>> getContacts({int? limit, int? offset});

  /// Searches active contacts locally by name (first, last, or full) or email.
  Future<List<Contact>> searchContacts(String query, {int? limit, int? offset});

  /// Retrieves an active contact by its [localId], or null if missing/deleted.
  Future<Contact?> getContactById(String localId);

  /// Updates an existing contact record in SQLite.
  Future<void> updateContact(Contact contact);

  /// Permanently removes a contact row from SQLite.
  Future<void> deleteContact(String localId);

  /// Soft-deletes a contact so it is hidden from UI queries immediately while
  /// preventing remote refreshes from resurrecting it before sync.
  Future<void> softDeleteContact(String localId);

  /// Updates the [syncStatus] (and optionally [remoteId]) of a contact row.
  Future<void> updateContactSyncState(
    String localId, {
    required SyncStatus syncStatus,
    int? remoteId,
  });

  /// Reactively observes active contacts, optionally filtered by [query].
  Stream<List<Contact>> watchContacts({String query = ''});

  /// Reactively observes a single active contact by [localId].
  Stream<Contact?> watchContactById(String localId);
}

/// Drift-backed implementation of [ContactsLocalDataSource].
final class ContactsLocalDataSourceImpl implements ContactsLocalDataSource {
  const ContactsLocalDataSourceImpl(this._db);

  final ContactsDatabase _db;

  @override
  Future<void> insertContact(Contact contact) async {
    await _runDbOperation(() async {
      await _db.into(_db.contactsTable).insert(_toCompanion(contact));
    });
  }

  @override
  Future<void> upsertContact(Contact contact) async {
    await _runDbOperation(() async {
      await _db
          .into(_db.contactsTable)
          .insertOnConflictUpdate(_toCompanion(contact));
    });
  }

  @override
  Future<void> upsertRemoteContacts(List<Contact> contacts) async {
    if (contacts.isEmpty) return;

    await _runDbOperation(() async {
      await _db.transaction(() async {
        final incomingIds = contacts.map((c) => c.localId).toList();
        final existingRows = await (_db.select(
          _db.contactsTable,
        )..where((t) => t.localId.isIn(incomingIds))).get();
        final existingById = {for (final row in existingRows) row.localId: row};

        for (final contact in contacts) {
          final existing = existingById[contact.localId];
          // Never overwrite unsynced local edits or soft-deleted contacts.
          if (existing != null &&
              (existing.isDeleted ||
                  existing.syncStatus != SyncStatus.synced.name)) {
            continue;
          }

          await _db
              .into(_db.contactsTable)
              .insertOnConflictUpdate(
                _toCompanion(contact, createdAt: existing?.createdAt),
              );
        }
      });
    });
  }

  @override
  Future<List<Contact>> getContacts({int? limit, int? offset}) async {
    return _runDbOperation(() async {
      final query = _db.select(_db.contactsTable)
        ..where((t) => t.isDeleted.equals(false))
        ..orderBy(_defaultOrdering);

      if (limit != null) {
        query.limit(limit, offset: offset);
      }

      final rows = await query.get();
      return rows.map(_toEntity).toList(growable: false);
    });
  }

  @override
  Future<List<Contact>> searchContacts(
    String query, {
    int? limit,
    int? offset,
  }) async {
    return _runDbOperation(() async {
      final stmt = _buildFilteredQuery(query);
      if (limit != null) {
        stmt.limit(limit, offset: offset);
      }
      final rows = await stmt.get();
      return rows.map(_toEntity).toList(growable: false);
    });
  }

  @override
  Future<Contact?> getContactById(String localId) async {
    return _runDbOperation(() async {
      final row =
          await (_db.select(_db.contactsTable)..where(
                (t) => t.localId.equals(localId) & t.isDeleted.equals(false),
              ))
              .getSingleOrNull();
      return row == null ? null : _toEntity(row);
    });
  }

  @override
  Future<void> updateContact(Contact contact) async {
    await _runDbOperation(() async {
      await (_db.update(
        _db.contactsTable,
      )..where((t) => t.localId.equals(contact.localId))).write(
        ContactsTableCompanion(
          remoteId: Value(contact.remoteId),
          firstName: Value(contact.firstName),
          lastName: Value(contact.lastName),
          email: Value(contact.email),
          phone: Value(contact.phone),
          imageUrl: Value(contact.imageUrl),
          address: Value(contact.address),
          city: Value(contact.city),
          companyName: Value(contact.companyName),
          companyTitle: Value(contact.companyTitle),
          syncStatus: Value(contact.syncStatus.name),
          updatedAt: Value(contact.updatedAt),
        ),
      );
    });
  }

  @override
  Future<void> deleteContact(String localId) async {
    await _runDbOperation(() async {
      await (_db.delete(
        _db.contactsTable,
      )..where((t) => t.localId.equals(localId))).go();
    });
  }

  @override
  Future<void> softDeleteContact(String localId) async {
    await _runDbOperation(() async {
      await (_db.update(
        _db.contactsTable,
      )..where((t) => t.localId.equals(localId))).write(
        ContactsTableCompanion(
          isDeleted: const Value(true),
          syncStatus: Value(SyncStatus.pending.name),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  @override
  Future<void> updateContactSyncState(
    String localId, {
    required SyncStatus syncStatus,
    int? remoteId,
  }) async {
    await _runDbOperation(() async {
      await (_db.update(
        _db.contactsTable,
      )..where((t) => t.localId.equals(localId))).write(
        ContactsTableCompanion(
          syncStatus: Value(syncStatus.name),
          remoteId: remoteId != null ? Value(remoteId) : const Value.absent(),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  @override
  Stream<List<Contact>> watchContacts({String query = ''}) {
    return _buildFilteredQuery(
      query,
    ).watch().map((rows) => rows.map(_toEntity).toList(growable: false));
  }

  @override
  Stream<Contact?> watchContactById(String localId) {
    return (_db.select(_db.contactsTable)
          ..where((t) => t.localId.equals(localId) & t.isDeleted.equals(false)))
        .watchSingleOrNull()
        .map((row) => row == null ? null : _toEntity(row));
  }

  SimpleSelectStatement<$ContactsTableTable, ContactRow> _buildFilteredQuery(
    String query,
  ) {
    final normalized = query.trim().toLowerCase();
    final stmt = _db.select(_db.contactsTable);

    if (normalized.isEmpty) {
      stmt.where((t) => t.isDeleted.equals(false));
    } else {
      final pattern = '%$normalized%';
      stmt.where((t) {
        final fullNameExpr = t.firstName + const Variable(' ') + t.lastName;
        return t.isDeleted.equals(false) &
            (t.firstName.lower().like(pattern) |
                t.lastName.lower().like(pattern) |
                fullNameExpr.lower().like(pattern) |
                t.email.lower().like(pattern));
      });
    }

    stmt.orderBy(_defaultOrdering);
    return stmt;
  }

  List<OrderingTerm Function($ContactsTableTable)> get _defaultOrdering => [
    (t) => OrderingTerm(expression: t.firstName.lower()),
    (t) => OrderingTerm(expression: t.lastName.lower()),
  ];

  ContactsTableCompanion _toCompanion(Contact contact, {DateTime? createdAt}) {
    return ContactsTableCompanion(
      localId: Value(contact.localId),
      remoteId: Value(contact.remoteId),
      firstName: Value(contact.firstName),
      lastName: Value(contact.lastName),
      email: Value(contact.email),
      phone: Value(contact.phone),
      imageUrl: Value(contact.imageUrl),
      address: Value(contact.address),
      city: Value(contact.city),
      companyName: Value(contact.companyName),
      companyTitle: Value(contact.companyTitle),
      syncStatus: Value(contact.syncStatus.name),
      isDeleted: const Value(false),
      createdAt: Value(createdAt ?? contact.updatedAt),
      updatedAt: Value(contact.updatedAt),
    );
  }

  Contact _toEntity(ContactRow row) {
    return Contact(
      localId: row.localId,
      remoteId: row.remoteId,
      firstName: row.firstName,
      lastName: row.lastName,
      email: row.email,
      phone: row.phone,
      imageUrl: row.imageUrl,
      address: row.address,
      city: row.city,
      companyName: row.companyName,
      companyTitle: row.companyTitle,
      syncStatus: SyncStatus.fromName(row.syncStatus),
      updatedAt: row.updatedAt,
    );
  }

  Future<T> _runDbOperation<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw CacheException('Local database operation failed.', cause: error);
    }
  }
}

/// Riverpod provider for [ContactsLocalDataSource].
final contactsLocalDataSourceProvider = Provider<ContactsLocalDataSource>((
  ref,
) {
  final database = ref.watch(contactsDatabaseProvider);
  return ContactsLocalDataSourceImpl(database);
});
