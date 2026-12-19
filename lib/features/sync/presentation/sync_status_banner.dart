import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/sync_operation.dart';
import 'sync_providers.dart';

/// Non-blocking overall synchronization status bar shown only when operations
/// are actively syncing, pending, or have failed.
class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary =
        ref.watch(syncSummaryProvider).asData?.value ?? const SyncSummary();
    final isOnline = ref.watch(isOnlineProvider);

    if (!summary.isSyncing && !summary.hasPending && !summary.hasFailed) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (summary.isSyncing) {
      return Material(
        color: colorScheme.primaryContainer.withValues(alpha: 0.45),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Synchronizing pending changes...',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (summary.hasFailed) {
      final count = summary.failedCount;
      return Material(
        color: AppTheme.failedRed.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              const Icon(
                Icons.sync_problem_outlined,
                size: 18,
                color: AppTheme.failedRed,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$count ${count == 1 ? 'change' : 'changes'} failed to sync.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              TextButton(
                key: const Key('retry_failed_sync_button'),
                onPressed: isOnline
                    ? () => ref
                          .read(syncRepositoryProvider)
                          .retryFailedOperations()
                    : null,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final pending = summary.pendingCount;
    return Material(
      color: AppTheme.pendingAmber.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            const Icon(
              Icons.schedule_outlined,
              size: 18,
              color: AppTheme.pendingAmber,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$pending ${pending == 1 ? 'change' : 'changes'} pending sync.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (isOnline)
              TextButton(
                key: const Key('sync_now_button'),
                onPressed: () =>
                    ref.read(syncRepositoryProvider).processQueue(),
                child: const Text('Sync Now'),
              ),
          ],
        ),
      ),
    );
  }
}
