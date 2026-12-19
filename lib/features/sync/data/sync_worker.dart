import 'dart:async';
import 'dart:convert';

import '../../../core/errors/exceptions.dart';
import '../../../core/network/connectivity_service.dart';
import '../../contacts/data/datasources/local/contacts_local_datasource.dart';
import '../../contacts/data/datasources/remote/contacts_remote_datasource.dart';
import '../../contacts/domain/entities/sync_status.dart';
import '../domain/sync_operation.dart';
import '../domain/sync_repository.dart';
import 'backoff_policy.dart';
import 'sync_queue_local_datasource.dart';

/// Background synchronization worker that drains the persistent SQLite sync
/// queue in chronological FIFO order with exponential backoff and single-flight
/// concurrency protection.
final class SyncWorker implements SyncRepository {
  SyncWorker({
    required SyncQueueLocalDataSource queueDataSource,
    required ContactsLocalDataSource localDataSource,
    required ContactsRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    this._backoffPolicy = const ExponentialBackoffPolicy(),
    DateTime Function()? clock,
  }) : _queue = queueDataSource,
       _local = localDataSource,
       _remote = remoteDataSource,
       _connectivity = connectivityService,
       _clock = clock ?? DateTime.now;

  final SyncQueueLocalDataSource _queue;
  final ContactsLocalDataSource _local;
  final ContactsRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final ExponentialBackoffPolicy _backoffPolicy;
  final DateTime Function() _clock;

  final StreamController<void> _statusTickController =
      StreamController<void>.broadcast();
  StreamSubscription<bool>? _connectivitySub;
  Timer? _retryTimer;

  bool _isProcessing = false;
  bool _pendingRunRequested = false;
  bool _hasRecoveredOnStart = false;
  bool _disposed = false;
  DateTime? _lastSyncedAt;

  /// Starts observing connectivity changes and triggers an initial sync pass
  /// to recover any pending work persisted across app restarts.
  void startListening() {
    if (_disposed || _connectivitySub != null) return;

    _connectivitySub = _connectivity.onConnectivityChanged.listen((online) {
      if (online && !_disposed) {
        unawaited(processQueue());
      }
    });

    // Attempt recovery + sync on startup if connectivity is already available.
    unawaited(processQueue());
  }

  @override
  Stream<SyncSummary> watchSyncSummary() {
    late StreamController<SyncSummary> controller;
    StreamSubscription<QueueCounts>? queueSub;
    StreamSubscription<void>? tickSub;
    var latestCounts = const QueueCounts(pendingCount: 0, failedCount: 0);

    void emit() {
      if (controller.isClosed) return;
      controller.add(
        SyncSummary(
          pendingCount: latestCounts.pendingCount,
          failedCount: latestCounts.failedCount,
          isSyncing: _isProcessing,
          lastSyncedAt: _lastSyncedAt,
        ),
      );
    }

    controller = StreamController<SyncSummary>(
      onListen: () {
        emit();
        queueSub = _queue.watchQueueCounts().listen((counts) {
          latestCounts = counts;
          emit();
        });
        tickSub = _statusTickController.stream.listen((_) => emit());
      },
      onCancel: () async {
        await queueSub?.cancel();
        await tickSub?.cancel();
      },
    );

    return controller.stream;
  }

  void _notifyStatusChanged() {
    if (!_statusTickController.isClosed) {
      _statusTickController.add(null);
    }
  }

  @override
  Future<void> processQueue() async {
    if (_disposed) return;

    // Single-flight guard: prevent overlapping workers from running simultaneously.
    if (_isProcessing) {
      _pendingRunRequested = true;
      return;
    }

    _isProcessing = true;
    _notifyStatusChanged();

    try {
      if (!_hasRecoveredOnStart) {
        await _queue.recoverStuckProcessingOperations(now: _clock());
        _hasRecoveredOnStart = true;
      }

      final online = await _connectivity.isConnected;
      if (!online || _disposed) return;

      final now = _clock().toUtc();
      final operations = await _queue.getEligibleOperations(now);
      final blockedContactIds = <String>{};
      DateTime? earliestNextRetry;

      for (final operation in operations) {
        if (_disposed) break;

        // Preserve strict per-contact ordering if an earlier op for this contact failed.
        if (blockedContactIds.contains(operation.contactLocalId)) {
          continue;
        }

        final claimed = await _queue.claimOperationForProcessing(
          operation.id,
          now: _clock(),
        );
        if (!claimed) continue;

        try {
          await _executeOperation(operation);
          await _queue.removeOperation(operation.id);
          _lastSyncedAt = _clock().toUtc();
        } catch (error) {
          blockedContactIds.add(operation.contactLocalId);
          final nextRetry = await _handleOperationFailure(operation, error);
          if (nextRetry != null &&
              (earliestNextRetry == null ||
                  nextRetry.isBefore(earliestNextRetry))) {
            earliestNextRetry = nextRetry;
          }

          // If we lost network connectivity altogether, stop attempting further remote calls.
          if (error is NetworkException) {
            break;
          }
        }
      }

      _scheduleNextRetryTimer(earliestNextRetry);
    } finally {
      _isProcessing = false;
      _notifyStatusChanged();

      if (_pendingRunRequested && !_disposed) {
        _pendingRunRequested = false;
        unawaited(processQueue());
      }
    }
  }

  Future<void> _executeOperation(SyncOperation operation) async {
    final payload = _decodePayload(operation.payloadJson);

    switch (operation.operationType) {
      case SyncOperationType.create:
        final createdDto = await _remote.createUser(payload);
        await _local.updateContactSyncState(
          operation.contactLocalId,
          syncStatus: SyncStatus.synced,
          remoteId: createdDto.id,
        );

      case SyncOperationType.update:
        final remoteId = _extractInt(payload['remoteId']);
        if (remoteId != null) {
          await _remote.updateUser(remoteId, payload);
          await _local.updateContactSyncState(
            operation.contactLocalId,
            syncStatus: SyncStatus.synced,
          );
        } else {
          // Fallback: if contact has no remoteId yet, create it remotely.
          final createdDto = await _remote.createUser(payload);
          await _local.updateContactSyncState(
            operation.contactLocalId,
            syncStatus: SyncStatus.synced,
            remoteId: createdDto.id,
          );
        }

      case SyncOperationType.delete:
        final remoteId = _extractInt(payload['remoteId']);
        if (remoteId != null) {
          try {
            await _remote.deleteUser(remoteId);
          } on NotFoundException {
            // Resource is already absent on the server — treat delete as succeeded.
          }
        }
        // Keep the contact soft-deleted in SQLite (syncStatus = synced) so DummyJSON's
        // simulated delete does not resurrect the contact on subsequent refreshes.
        await _local.updateContactSyncState(
          operation.contactLocalId,
          syncStatus: SyncStatus.synced,
        );
    }
  }

  Future<DateTime?> _handleOperationFailure(
    SyncOperation operation,
    Object error,
  ) async {
    final nextRetryCount = operation.retryCount + 1;
    final errorMessage = error is AppException
        ? error.message
        : error.toString();

    if (!_backoffPolicy.canRetry(nextRetryCount, error)) {
      await _queue.markFailedPermanently(
        operation.id,
        retryCount: nextRetryCount,
        error: errorMessage,
        now: _clock(),
      );
      await _local.updateContactSyncState(
        operation.contactLocalId,
        syncStatus: SyncStatus.failed,
      );
      return null;
    }

    final delay = _backoffPolicy.delayForAttempt(nextRetryCount);
    final nextRetryAt = _clock().toUtc().add(delay);

    await _queue.markRetryScheduled(
      operation.id,
      retryCount: nextRetryCount,
      nextRetryAt: nextRetryAt,
      error: errorMessage,
      now: _clock(),
    );
    await _local.updateContactSyncState(
      operation.contactLocalId,
      syncStatus: SyncStatus.pending,
    );
    return nextRetryAt;
  }

  void _scheduleNextRetryTimer(DateTime? nextRetryAt) {
    _retryTimer?.cancel();
    _retryTimer = null;
    if (nextRetryAt == null || _disposed) return;

    final delay = nextRetryAt.difference(_clock().toUtc());
    final safeDelay = delay.isNegative ? Duration.zero : delay;
    _retryTimer = Timer(safeDelay, () {
      if (!_disposed) {
        unawaited(processQueue());
      }
    });
  }

  @override
  Future<void> retryFailedOperations() async {
    if (_disposed) return;
    _retryTimer?.cancel();
    _retryTimer = null;
    await _queue.resetFailedOperations(now: _clock());
    await processQueue();
  }

  Map<String, dynamic> _decodePayload(String payloadJson) {
    final decoded = jsonDecode(payloadJson);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw const FormatException(
      'Sync operation payload must be a JSON object.',
    );
  }

  int? _extractInt(Object? value) {
    return switch (value) {
      int v => v,
      num v => v.toInt(),
      String v => int.tryParse(v),
      _ => null,
    };
  }

  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _statusTickController.close();
  }
}
