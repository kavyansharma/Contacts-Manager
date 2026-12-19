import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/errors/exceptions.dart';
import '../../contacts/data/datasources/local/contacts_database.dart';
import '../../contacts/domain/entities/contact.dart';
import '../../contacts/domain/entities/sync_status.dart';
import '../domain/sync_operation.dart';

/// Queue status values stored in `sync_queue.status`.
abstract final class SyncQueueItemStatus {
  static const String pending = 'pending';
  static const String processing = 'processing';
  static const String failed = 'failed';
}

/// Snapshot of queue item counts exposed reactively to the sync summary.
class QueueCounts {
  const QueueCounts({required this.pendingCount, required this.failedCount});

  final int pendingCount;
  final int failedCount;
}

/// Persistent Drift SQLite data source for the offline synchronization queue.
///
/// Implements transactional coalescing so multiple offline edits or
/// create-then-delete sequences for the same contact never create duplicate
/// or out-of-order operations.
final class SyncQueueLocalDataSource {
  const SyncQueueLocalDataSource(this._db);

  final ContactsDatabase _db;

  /// Enqueues a `create` operation for a newly created offline contact.
  Future<void> enqueueCreate(Contact contact, {DateTime? now}) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final payload = encodeContactPayload(contact);

    await _runDb(() async {
      await _db.transaction(() async {
        await _db
            .into(_db.syncQueueTable)
            .insert(
              SyncQueueTableCompanion.insert(
                contactLocalId: contact.localId,
                operationType: SyncOperationType.create.name,
                payloadJson: Value(payload),
                status: const Value(SyncQueueItemStatus.pending),
                createdAt: timestamp,
                updatedAt: timestamp,
              ),
            );
      });
    });
  }

  /// Enqueues or coalesces an `update` operation for [contact].
  ///
  /// - If a pending/failed `create` already exists for this contact, updates its
  ///   payload in place so the server receives one clean `create`.
  /// - If a pending/failed `update` already exists, replaces its payload in place.
  /// - Otherwise inserts a new `update` operation.
  Future<void> enqueueUpdate(Contact contact, {DateTime? now}) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final payload = encodeContactPayload(contact);

    await _runDb(() async {
      await _db.transaction(() async {
        final existing =
            await (_db.select(_db.syncQueueTable)
                  ..where((t) => t.contactLocalId.equals(contact.localId))
                  ..orderBy([(t) => OrderingTerm.asc(t.id)]))
                .get();

        // Coalesce into existing non-processing create or update operation.
        final coalescable = existing.where(
          (row) =>
              row.status != SyncQueueItemStatus.processing &&
              (row.operationType == SyncOperationType.create.name ||
                  row.operationType == SyncOperationType.update.name),
        );

        if (coalescable.isNotEmpty) {
          final target = coalescable.last;
          await (_db.update(
            _db.syncQueueTable,
          )..where((t) => t.id.equals(target.id))).write(
            SyncQueueTableCompanion(
              payloadJson: Value(payload),
              status: const Value(SyncQueueItemStatus.pending),
              retryCount: const Value(0),
              nextRetryAt: const Value(null),
              lastError: const Value(null),
              updatedAt: Value(timestamp),
            ),
          );
          return;
        }

        await _db
            .into(_db.syncQueueTable)
            .insert(
              SyncQueueTableCompanion.insert(
                contactLocalId: contact.localId,
                operationType: SyncOperationType.update.name,
                payloadJson: Value(payload),
                status: const Value(SyncQueueItemStatus.pending),
                createdAt: timestamp,
                updatedAt: timestamp,
              ),
            );
      });
    });
  }

  /// Enqueues or coalesces a `delete` operation for [contactLocalId].
  ///
  /// - If the contact was created offline and has an unsynced `create` in the
  ///   queue, removes all queued operations for that contact (cancelling sync).
  /// - Otherwise removes any pending `update` operations and queues a single
  ///   `delete` operation carrying [remoteId].
  Future<void> enqueueDelete(
    String contactLocalId, {
    int? remoteId,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();

    await _runDb(() async {
      await _db.transaction(() async {
        final existing =
            await (_db.select(_db.syncQueueTable)
                  ..where((t) => t.contactLocalId.equals(contactLocalId))
                  ..orderBy([(t) => OrderingTerm.asc(t.id)]))
                .get();

        final hasUnsyncedCreate = existing.any(
          (row) => row.operationType == SyncOperationType.create.name,
        );

        if (hasUnsyncedCreate && remoteId == null) {
          await (_db.delete(
            _db.syncQueueTable,
          )..where((t) => t.contactLocalId.equals(contactLocalId))).go();
          return;
        }

        // Remove superseded pending/failed update operations.
        await (_db.delete(_db.syncQueueTable)..where(
              (t) =>
                  t.contactLocalId.equals(contactLocalId) &
                  t.operationType.equals(SyncOperationType.update.name) &
                  t.status.isNotValue(SyncQueueItemStatus.processing),
            ))
            .go();

        final alreadyHasDelete = existing.any(
          (row) => row.operationType == SyncOperationType.delete.name,
        );
        if (alreadyHasDelete) return;

        await _db
            .into(_db.syncQueueTable)
            .insert(
              SyncQueueTableCompanion.insert(
                contactLocalId: contactLocalId,
                operationType: SyncOperationType.delete.name,
                payloadJson: Value(jsonEncode({'remoteId': remoteId})),
                status: const Value(SyncQueueItemStatus.pending),
                createdAt: timestamp,
                updatedAt: timestamp,
              ),
            );
      });
    });
  }

  /// Recovers any operations left in `processing` state after an unexpected app restart.
  Future<int> recoverStuckProcessingOperations({DateTime? now}) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    return _runDb(() async {
      return (_db.update(
        _db.syncQueueTable,
      )..where((t) => t.status.equals(SyncQueueItemStatus.processing))).write(
        SyncQueueTableCompanion(
          status: const Value(SyncQueueItemStatus.pending),
          updatedAt: Value(timestamp),
        ),
      );
    });
  }

  /// Returns all queued operations in chronological FIFO order (for inspection/tests).
  Future<List<SyncOperation>> getAllOperations() async {
    return _runDb(() async {
      final rows =
          await (_db.select(_db.syncQueueTable)..orderBy([
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.id),
              ]))
              .get();
      return rows.map(_toEntity).toList(growable: false);
    });
  }

  /// Returns pending operations eligible to execute at [now], ordered chronologically.
  Future<List<SyncOperation>> getEligibleOperations(DateTime now) async {
    final utcNow = now.toUtc();
    return _runDb(() async {
      final rows =
          await (_db.select(_db.syncQueueTable)
                ..where(
                  (t) =>
                      t.status.equals(SyncQueueItemStatus.pending) &
                      (t.nextRetryAt.isNull() |
                          t.nextRetryAt.isSmallerOrEqualValue(utcNow)),
                )
                ..orderBy([
                  (t) => OrderingTerm.asc(t.createdAt),
                  (t) => OrderingTerm.asc(t.id),
                ]))
              .get();
      return rows.map(_toEntity).toList(growable: false);
    });
  }

  /// Atomically marks an operation as `processing` only if it is currently `pending`.
  /// Returns `true` if claimed successfully, preventing duplicate processing.
  Future<bool> claimOperationForProcessing(
    int operationId, {
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    return _runDb(() async {
      final updated =
          await (_db.update(_db.syncQueueTable)..where(
                (t) =>
                    t.id.equals(operationId) &
                    t.status.equals(SyncQueueItemStatus.pending),
              ))
              .write(
                SyncQueueTableCompanion(
                  status: const Value(SyncQueueItemStatus.processing),
                  updatedAt: Value(timestamp),
                ),
              );
      return updated > 0;
    });
  }

  /// Removes a completed operation from the queue safely.
  Future<void> removeOperation(int operationId) async {
    await _runDb(() async {
      await (_db.delete(
        _db.syncQueueTable,
      )..where((t) => t.id.equals(operationId))).go();
    });
  }

  /// Schedules a transient failure for retry at [nextRetryAt].
  Future<void> markRetryScheduled(
    int operationId, {
    required int retryCount,
    required DateTime nextRetryAt,
    required String error,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    await _runDb(() async {
      await (_db.update(
        _db.syncQueueTable,
      )..where((t) => t.id.equals(operationId))).write(
        SyncQueueTableCompanion(
          status: const Value(SyncQueueItemStatus.pending),
          retryCount: Value(retryCount),
          nextRetryAt: Value(nextRetryAt.toUtc()),
          lastError: Value(error),
          updatedAt: Value(timestamp),
        ),
      );
    });
  }

  /// Marks an operation as permanently `failed` so it is not retried automatically.
  Future<void> markFailedPermanently(
    int operationId, {
    required int retryCount,
    required String error,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    await _runDb(() async {
      await (_db.update(
        _db.syncQueueTable,
      )..where((t) => t.id.equals(operationId))).write(
        SyncQueueTableCompanion(
          status: const Value(SyncQueueItemStatus.failed),
          retryCount: Value(retryCount),
          nextRetryAt: const Value(null),
          lastError: Value(error),
          updatedAt: Value(timestamp),
        ),
      );
    });
  }

  /// Resets failed (and backoff-delayed) operations to `pending` for manual retry
  /// and resets their contacts' sync status to `pending`.
  Future<void> resetFailedOperations({DateTime? now}) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    await _runDb(() async {
      await _db.transaction(() async {
        final failedOrDelayed =
            await (_db.select(_db.syncQueueTable)..where(
                  (t) =>
                      t.status.equals(SyncQueueItemStatus.failed) |
                      (t.status.equals(SyncQueueItemStatus.pending) &
                          t.nextRetryAt.isNotNull()),
                ))
                .get();

        if (failedOrDelayed.isEmpty) return;

        final affectedContactIds = failedOrDelayed
            .map((row) => row.contactLocalId)
            .toSet()
            .toList();

        await (_db.update(_db.syncQueueTable)..where(
              (t) => t.id.isIn(failedOrDelayed.map((r) => r.id).toList()),
            ))
            .write(
              SyncQueueTableCompanion(
                status: const Value(SyncQueueItemStatus.pending),
                retryCount: const Value(0),
                nextRetryAt: const Value(null),
                lastError: const Value(null),
                updatedAt: Value(timestamp),
              ),
            );

        await (_db.update(
          _db.contactsTable,
        )..where((t) => t.localId.isIn(affectedContactIds))).write(
          ContactsTableCompanion(
            syncStatus: Value(SyncStatus.pending.name),
            updatedAt: Value(timestamp),
          ),
        );
      });
    });
  }

  /// Reactively watches pending (including processing) and failed operation counts.
  Stream<QueueCounts> watchQueueCounts() {
    return _db.select(_db.syncQueueTable).watch().map((rows) {
      var pending = 0;
      var failed = 0;
      for (final row in rows) {
        if (row.status == SyncQueueItemStatus.failed) {
          failed += 1;
        } else {
          pending += 1;
        }
      }
      return QueueCounts(pendingCount: pending, failedCount: failed);
    });
  }

  static String encodeContactPayload(Contact contact) {
    return jsonEncode({
      'localId': contact.localId,
      'remoteId': contact.remoteId,
      'firstName': contact.firstName,
      'lastName': contact.lastName,
      'email': contact.email,
      'phone': contact.phone,
      'image': contact.imageUrl,
      'address': {'address': contact.address, 'city': contact.city},
      'company': {'name': contact.companyName, 'title': contact.companyTitle},
    });
  }

  SyncOperation _toEntity(SyncQueueRow row) {
    return SyncOperation(
      id: row.id,
      contactLocalId: row.contactLocalId,
      operationType: SyncOperationType.fromName(row.operationType),
      payloadJson: row.payloadJson,
      retryCount: row.retryCount,
      nextRetryAt: row.nextRetryAt?.toUtc(),
      lastError: row.lastError,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
    );
  }

  Future<T> _runDb<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw CacheException(
        'Sync queue database operation failed.',
        cause: error,
      );
    }
  }
}
