import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/network/connectivity_service.dart';
import '../../data/repositories/contacts_repository_impl.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_status.dart';
import '../../domain/repositories/contacts_repository.dart';
import 'contacts_state.dart';

/// Riverpod 3 [Notifier] managing the contacts list, search debounce,
/// pagination, local CRUD actions, and error/loading states.
///
/// The local SQLite database (via [ContactsRepository.watchContacts]) remains
/// the single source of truth for [ContactsState.contacts].
class ContactsNotifier extends Notifier<ContactsState> {
  StreamSubscription<List<Contact>>? _contactsSubscription;
  Timer? _searchDebounceTimer;
  int _searchRequestToken = 0;
  int _localIdCounter = 0;
  bool _isLoadingInitial = false;
  bool _disposed = false;

  ContactsRepository get _repository => ref.read(contactsRepositoryProvider);
  ConnectivityService get _connectivity =>
      ref.read(connectivityServiceProvider);

  @override
  ContactsState build() {
    _disposed = false;
    _isLoadingInitial = false;
    _searchRequestToken = 0;

    // Ensure repository & connectivity dependencies are tracked by Riverpod.
    ref.watch(contactsRepositoryProvider);
    ref.watch(connectivityServiceProvider);

    ref.onDispose(_dispose);

    _subscribeToLocalContacts('');
    Future.microtask(loadInitial);

    return const ContactsState();
  }

  void _dispose() {
    _disposed = true;
    _searchDebounceTimer?.cancel();
    _searchDebounceTimer = null;
    _contactsSubscription?.cancel();
    _contactsSubscription = null;
  }

  void _subscribeToLocalContacts(String query) {
    _contactsSubscription?.cancel();
    _contactsSubscription = _repository
        .watchContacts(query: query)
        .listen(
          (contacts) {
            if (_disposed) return;
            state = state.copyWith(
              contacts: contacts,
              // Once cached rows arrive, drop the initial loading spinner immediately.
              isInitialLoading: contacts.isNotEmpty
                  ? false
                  : state.isInitialLoading,
              clearError: contacts.isNotEmpty && state.error is CacheFailure,
            );
          },
          onError: (Object error, StackTrace _) {
            if (_disposed) return;
            state = state.copyWith(
              isInitialLoading: false,
              error: failureFromException(error),
            );
          },
        );
  }

  /// Loads the first remote page (limit: 20, skip: 0) into SQLite.
  Future<void> loadInitial() async {
    if (_disposed || _isLoadingInitial) return;
    _isLoadingInitial = true;

    try {
      final online = await _connectivity.isConnected;
      if (_disposed) return;

      if (!online) {
        state = state.copyWith(
          isInitialLoading: false,
          error: state.contacts.isEmpty ? const NetworkFailure() : null,
        );
        return;
      }

      final page = await _repository.fetchRemotePage(
        limit: AppConstants.defaultPageSize,
        skip: 0,
      );
      if (_disposed) return;

      state = state.copyWith(
        isInitialLoading: false,
        nextSkip: page.skip + page.fetchedCount,
        totalRemote: page.total,
        hasMore: page.hasMore,
        clearError: true,
      );
    } catch (error) {
      if (_disposed) return;
      state = state.copyWith(
        isInitialLoading: false,
        error: failureFromException(error),
      );
    } finally {
      _isLoadingInitial = false;
    }
  }

  /// Fetches the next remote page for infinite scrolling.
  ///
  /// Prevents duplicate concurrent requests and preserves cached contacts on error.
  Future<void> loadMore() async {
    if (_disposed ||
        state.isInitialLoading ||
        state.isLoadingMore ||
        state.isRefreshing ||
        state.isSearchActive ||
        !state.hasMore) {
      return;
    }

    // Set loading flag synchronously before any await to prevent duplicate calls.
    state = state.copyWith(isLoadingMore: true, clearError: true);

    try {
      final online = await _connectivity.isConnected;
      if (_disposed) return;

      if (!online) {
        state = state.copyWith(
          isLoadingMore: false,
          error: const NetworkFailure(),
        );
        return;
      }

      final page = await _repository.fetchRemotePage(
        limit: AppConstants.defaultPageSize,
        skip: state.nextSkip,
      );
      if (_disposed) return;

      state = state.copyWith(
        isLoadingMore: false,
        nextSkip: page.skip + page.fetchedCount,
        totalRemote: page.total,
        hasMore: page.hasMore,
        clearError: true,
      );
    } catch (error) {
      if (_disposed) return;
      state = state.copyWith(
        isLoadingMore: false,
        error: failureFromException(error),
      );
    }
  }

  /// Pull-to-refresh: resets pagination offset to 0 (or refreshes active search)
  /// without discarding cached contacts if the network fails.
  Future<void> refresh() async {
    if (_disposed || state.isRefreshing) return;

    // Set refreshing flag synchronously before any await to prevent duplicate calls.
    state = state.copyWith(isRefreshing: true, clearError: true);

    try {
      final online = await _connectivity.isConnected;
      if (_disposed) return;

      if (!online) {
        state = state.copyWith(
          isRefreshing: false,
          error: const NetworkFailure(),
        );
        return;
      }

      if (state.isSearchActive) {
        final query = state.searchQuery.trim();
        final token = ++_searchRequestToken;
        await _repository.searchRemote(query);
        if (_disposed || token != _searchRequestToken) return;
        state = state.copyWith(isRefreshing: false, clearError: true);
      } else {
        final page = await _repository.fetchRemotePage(
          limit: AppConstants.defaultPageSize,
          skip: 0,
        );
        if (_disposed) return;

        state = state.copyWith(
          isRefreshing: false,
          nextSkip: page.skip + page.fetchedCount,
          totalRemote: page.total,
          hasMore: page.hasMore,
          clearError: true,
        );
      }
    } catch (error) {
      if (_disposed) return;
      state = state.copyWith(
        isRefreshing: false,
        error: failureFromException(error),
      );
    }
  }

  /// Updates the search query with a ~350 ms debounce and stale-response guard.
  void onSearchChanged(String rawQuery) {
    if (_disposed) return;

    _searchDebounceTimer?.cancel();
    final token = ++_searchRequestToken;
    final trimmed = rawQuery.trim();

    state = state.copyWith(
      searchQuery: rawQuery,
      isSearching: trimmed.isNotEmpty,
      clearError: true,
    );

    if (trimmed.isEmpty) {
      _subscribeToLocalContacts('');
      return;
    }

    _searchDebounceTimer = Timer(AppConstants.searchDebounceDuration, () {
      _executeSearch(trimmed, token);
    });
  }

  Future<void> _executeSearch(String query, int token) async {
    if (_disposed || token != _searchRequestToken) return;

    // Immediately filter local SQLite contacts so offline/local results appear fast.
    _subscribeToLocalContacts(query);

    final online = await _connectivity.isConnected;
    if (_disposed || token != _searchRequestToken) return;

    if (!online) {
      // Avoid unnecessary API calls while offline; local SQLite results are already shown.
      state = state.copyWith(isSearching: false);
      return;
    }

    try {
      await _repository.searchRemote(query);
      if (_disposed || token != _searchRequestToken) return;
      state = state.copyWith(isSearching: false, clearError: true);
    } catch (error) {
      if (_disposed || token != _searchRequestToken) return;
      state = state.copyWith(
        isSearching: false,
        error: failureFromException(error),
      );
    }
  }

  /// Clears the active search query and restores the full local contact stream.
  void clearSearch() {
    onSearchChanged('');
  }

  /// Creates a new contact immediately in SQLite with [SyncStatus.pending].
  Future<Contact?> createContact({
    required String firstName,
    String lastName = '',
    String email = '',
    String phone = '',
    String imageUrl = '',
    String address = '',
    String city = '',
    String companyName = '',
    String companyTitle = '',
  }) async {
    if (_disposed || state.isSubmitting) return null;

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final now = DateTime.now().toUtc();
      _localIdCounter += 1;
      final contact = Contact(
        localId: 'local_${now.microsecondsSinceEpoch}_$_localIdCounter',
        firstName: firstName.trim(),
        lastName: lastName.trim(),
        email: email.trim(),
        phone: phone.trim(),
        imageUrl: imageUrl.trim(),
        address: address.trim(),
        city: city.trim(),
        companyName: companyName.trim(),
        companyTitle: companyTitle.trim(),
        syncStatus: SyncStatus.pending,
        updatedAt: now,
      );

      final saved = await _repository.createContact(contact);
      if (_disposed) return saved;

      state = state.copyWith(isSubmitting: false, clearError: true);
      return saved;
    } catch (error) {
      if (!_disposed) {
        state = state.copyWith(
          isSubmitting: false,
          error: failureFromException(error),
        );
      }
      return null;
    }
  }

  /// Updates an existing contact immediately in SQLite with [SyncStatus.pending].
  Future<Contact?> updateContact(Contact contact) async {
    if (_disposed || state.isSubmitting) return null;

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final saved = await _repository.updateContact(contact);
      if (_disposed) return saved;

      state = state.copyWith(isSubmitting: false, clearError: true);
      return saved;
    } catch (error) {
      if (!_disposed) {
        state = state.copyWith(
          isSubmitting: false,
          error: failureFromException(error),
        );
      }
      return null;
    }
  }

  /// Deletes (or soft-deletes) a contact immediately from SQLite.
  Future<bool> deleteContact(String localId) async {
    if (_disposed || state.isSubmitting) return false;

    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      await _repository.deleteContact(localId);
      if (_disposed) return true;

      state = state.copyWith(isSubmitting: false, clearError: true);
      return true;
    } catch (error) {
      if (!_disposed) {
        state = state.copyWith(
          isSubmitting: false,
          error: failureFromException(error),
        );
      }
      return false;
    }
  }

  /// Retrieves a single contact by [localId] from SQLite (with remote fallback if missing).
  Future<Contact?> getContactById(String localId) async {
    try {
      return await _repository.getContactById(localId);
    } catch (error) {
      if (!_disposed) {
        state = state.copyWith(error: failureFromException(error));
      }
      return null;
    }
  }

  /// Dismisses the current non-blocking error banner.
  void clearError() {
    if (_disposed) return;
    state = state.copyWith(clearError: true);
  }
}

/// Primary Riverpod 3 [NotifierProvider] for the contacts list and actions.
final contactsProvider = NotifierProvider<ContactsNotifier, ContactsState>(
  ContactsNotifier.new,
);
