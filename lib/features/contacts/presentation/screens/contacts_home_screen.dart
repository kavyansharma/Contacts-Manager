import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../shared/widgets/connectivity_banner.dart';
import '../../../sync/presentation/sync_status_banner.dart';
import '../providers/contacts_providers.dart';
import '../widgets/contact_list_tile.dart';
import '../widgets/contact_search_bar.dart';

/// Main contacts directory screen with search, infinite scrolling, pull-to-refresh,
/// connectivity indicator, and offline-first local SQLite reactivity.
class ContactsHomeScreen extends ConsumerStatefulWidget {
  const ContactsHomeScreen({super.key});

  @override
  ConsumerState<ContactsHomeScreen> createState() => _ContactsHomeScreenState();
}

class _ContactsHomeScreenState extends ConsumerState<ContactsHomeScreen> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >=
        position.maxScrollExtent - AppConstants.scrollLoadMoreThreshold) {
      ref.read(contactsProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(contactsProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final count = state.contacts.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConstants.appName),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: ConnectivityStatusChip(),
          ),
        ],
      ),
      body: Column(
        children: [
          const OfflineBanner(),
          const SyncStatusBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ContactSearchBar(),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      state.isSearchActive
                          ? '$count matching ${count == 1 ? 'contact' : 'contacts'}'
                          : '$count ${count == 1 ? 'contact' : 'contacts'}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    if (state.isRefreshing)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (state.showInlineError)
            _InlineErrorBanner(
              message: state.error!.message,
              onRetry: () => ref.read(contactsProvider.notifier).refresh(),
              onDismiss: () => ref.read(contactsProvider.notifier).clearError(),
            ),
          Expanded(child: _buildBody(context, state)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_contact_fab'),
        tooltip: 'Add new contact',
        onPressed: () => context.pushNamed(AppRoutes.addContactName),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Contact'),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ContactsState state) {
    if (state.isInitialLoading && state.contacts.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading contacts...'),
          ],
        ),
      );
    }

    if (state.showFullScreenError) {
      return _FullScreenErrorView(
        message: state.error!.message,
        onRetry: () => ref.read(contactsProvider.notifier).loadInitial(),
      );
    }

    if (state.isEmpty) {
      return _EmptyContactsView(
        isSearchActive: state.isSearchActive,
        searchQuery: state.searchQuery,
        onClearSearch: () => ref.read(contactsProvider.notifier).clearSearch(),
        onAddContact: () => context.pushNamed(AppRoutes.addContactName),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(contactsProvider.notifier).refresh(),
      child: ListView.separated(
        key: const Key('contacts_list_view'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        itemCount: state.contacts.length + (state.isLoadingMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index >= state.contacts.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            );
          }

          final contact = state.contacts[index];
          return ContactListTile(
            key: ValueKey(contact.localId),
            contact: contact,
            onTap: () => context.pushNamed(
              AppRoutes.contactDetailsName,
              pathParameters: {'id': contact.localId},
            ),
          );
        },
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                  ),
                ),
              ),
              TextButton(onPressed: onRetry, child: const Text('Retry')),
              IconButton(
                tooltip: 'Dismiss error',
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: colorScheme.onErrorContainer,
                ),
                onPressed: onDismiss,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FullScreenErrorView extends StatelessWidget {
  const _FullScreenErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 56,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Unable to load contacts',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyContactsView extends StatelessWidget {
  const _EmptyContactsView({
    required this.isSearchActive,
    required this.searchQuery,
    required this.onClearSearch,
    required this.onAddContact,
  });

  final bool isSearchActive;
  final String searchQuery;
  final VoidCallback onClearSearch;
  final VoidCallback onAddContact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSearchActive
                  ? Icons.search_off_outlined
                  : Icons.contacts_outlined,
              size: 60,
              color: theme.colorScheme.primary.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 16),
            Text(
              isSearchActive ? 'No matching contacts' : 'No contacts yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              isSearchActive
                  ? 'No saved contacts match "${searchQuery.trim()}".'
                  : 'Add your first contact or pull down to refresh.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (isSearchActive)
              OutlinedButton.icon(
                onPressed: onClearSearch,
                icon: const Icon(Icons.clear),
                label: const Text('Clear Search'),
              )
            else
              FilledButton.icon(
                onPressed: onAddContact,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add Contact'),
              ),
          ],
        ),
      ),
    );
  }
}
