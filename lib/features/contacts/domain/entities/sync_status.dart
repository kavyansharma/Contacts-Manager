/// Synchronization state of a local contact record.
enum SyncStatus {
  synced,
  pending,
  failed;

  static SyncStatus fromName(String value) {
    return SyncStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => SyncStatus.pending,
    );
  }
}
