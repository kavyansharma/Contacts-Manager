import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_constants.dart';

part 'contacts_database.g.dart';

/// SQLite table storing all locally persisted contacts (single source of truth).
@DataClassName('ContactRow')
class ContactsTable extends Table {
  @override
  String get tableName => 'contacts';

  /// Stable local primary key (e.g. `remote_<id>` or `local_<uuid>`).
  TextColumn get localId => text()();

  /// Remote DummyJSON numeric user ID, or null for offline-created contacts.
  IntColumn get remoteId => integer().nullable()();

  TextColumn get firstName => text()();
  TextColumn get lastName => text().withDefault(const Constant(''))();
  TextColumn get email => text().withDefault(const Constant(''))();
  TextColumn get phone => text().withDefault(const Constant(''))();
  TextColumn get imageUrl => text().withDefault(const Constant(''))();
  TextColumn get address => text().withDefault(const Constant(''))();
  TextColumn get city => text().withDefault(const Constant(''))();
  TextColumn get companyName => text().withDefault(const Constant(''))();
  TextColumn get companyTitle => text().withDefault(const Constant(''))();

  /// Sync status string: `synced`, `pending`, or `failed`.
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  /// Soft-delete flag so deleted remote contacts are hidden immediately and
  /// are not resurrected during remote refresh prior to or after simulated sync.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {localId};
}

/// Persistent SQLite queue for pending offline mutations (`create`, `update`, `delete`).
@DataClassName('SyncQueueRow')
class SyncQueueTable extends Table {
  @override
  String get tableName => 'sync_queue';

  /// Strictly increasing unique operation ID preserving FIFO order.
  IntColumn get id => integer().autoIncrement()();

  /// Local ID of the target contact in [ContactsTable].
  TextColumn get contactLocalId => text()();

  /// Operation type: `create`, `update`, or `delete`.
  TextColumn get operationType => text()();

  /// Serialized JSON payload for the mutation.
  TextColumn get payloadJson => text().withDefault(const Constant('{}'))();

  /// Queue status: `pending`, `processing`, or `failed`.
  TextColumn get status => text().withDefault(const Constant('pending'))();

  /// Number of failed attempts so far.
  IntColumn get retryCount => integer().withDefault(const Constant(0))();

  /// Earliest timestamp when this operation is eligible for retry.
  DateTimeColumn get nextRetryAt => dateTime().nullable()();

  /// Human-readable error from the most recent failed attempt.
  TextColumn get lastError => text().nullable()();

  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// Drift SQLite database for Contacts Manager.
@DriftDatabase(tables: [ContactsTable, SyncQueueTable])
class ContactsDatabase extends _$ContactsDatabase {
  ContactsDatabase([QueryExecutor? executor])
    : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(syncQueueTable);
      }
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: AppConstants.databaseName);
  }
}

/// Riverpod provider for the singleton [ContactsDatabase].
final contactsDatabaseProvider = Provider<ContactsDatabase>((ref) {
  final database = ContactsDatabase();
  ref.onDispose(database.close);
  return database;
});
