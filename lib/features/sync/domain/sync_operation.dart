/// Type of mutation queued for remote synchronization.
enum SyncOperationType {
  create,
  update,
  delete;

  static SyncOperationType fromName(String value) {
    return SyncOperationType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => SyncOperationType.update,
    );
  }
}

/// Domain entity representing a queued offline mutation.
class SyncOperation {
  const SyncOperation({
    required this.id,
    required this.contactLocalId,
    required this.operationType,
    required this.payloadJson,
    this.retryCount = 0,
    this.nextRetryAt,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String contactLocalId;
  final SyncOperationType operationType;
  final String payloadJson;
  final int retryCount;
  final DateTime? nextRetryAt;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Aggregated synchronization state exposed to the UI.
class SyncSummary {
  const SyncSummary({
    this.pendingCount = 0,
    this.failedCount = 0,
    this.isSyncing = false,
    this.lastSyncedAt,
  });

  final int pendingCount;
  final int failedCount;
  final bool isSyncing;
  final DateTime? lastSyncedAt;

  bool get hasPending => pendingCount > 0;
  bool get hasFailed => failedCount > 0;
}
