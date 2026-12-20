import 'sync_repository.dart';

/// Triggers processing of pending or failed offline contact sync operations.
final class SyncContactsUseCase {
  const SyncContactsUseCase(this._syncRepository);

  final SyncRepository _syncRepository;

  /// Drains eligible pending operations in the persistent sync queue.
  Future<void> call() {
    return _syncRepository.processQueue();
  }

  /// Resets failed/delayed operations and immediately triggers synchronization.
  Future<void> retryFailed() {
    return _syncRepository.retryFailedOperations();
  }
}
