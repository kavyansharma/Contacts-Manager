import 'sync_operation.dart';

/// Domain repository contract for managing the offline synchronization queue.
abstract interface class SyncRepository {
  /// Emits live updates for pending/failed queue counts and sync activity.
  Stream<SyncSummary> watchSyncSummary();

  /// Processes all eligible pending operations in FIFO order.
  Future<void> processQueue();

  /// Resets retry timers on failed operations and immediately triggers a sync run.
  Future<void> retryFailedOperations();
}
