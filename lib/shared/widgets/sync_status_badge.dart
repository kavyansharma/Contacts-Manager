import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../features/contacts/domain/entities/sync_status.dart';

/// Visual badge showing a contact's synchronization status (Synced, Pending, Failed).
class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final SyncStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      SyncStatus.synced => (
        'Synced',
        Icons.cloud_done_outlined,
        AppTheme.syncedGreen,
      ),
      SyncStatus.pending => (
        'Pending',
        Icons.schedule_outlined,
        AppTheme.pendingAmber,
      ),
      SyncStatus.failed => ('Failed', Icons.error_outline, AppTheme.failedRed),
    };

    return Tooltip(
      message: 'Sync status: $label',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 13 : 15, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
