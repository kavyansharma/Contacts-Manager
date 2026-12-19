import '../../../../core/errors/failures.dart';
import '../../domain/entities/contact.dart';

/// Immutable pagination metadata slice exposed to UI widgets.
class PaginationState {
  const PaginationState({
    required this.nextSkip,
    required this.totalRemote,
    required this.hasMore,
    required this.isLoadingMore,
  });

  final int nextSkip;
  final int totalRemote;
  final bool hasMore;
  final bool isLoadingMore;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PaginationState &&
        other.nextSkip == nextSkip &&
        other.totalRemote == totalRemote &&
        other.hasMore == hasMore &&
        other.isLoadingMore == isLoadingMore;
  }

  @override
  int get hashCode =>
      Object.hash(nextSkip, totalRemote, hasMore, isLoadingMore);
}

/// Immutable state managed by [ContactsNotifier].
///
/// [contacts] always reflects the local SQLite database stream (single source of truth).
class ContactsState {
  const ContactsState({
    this.contacts = const [],
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isSearching = false,
    this.isSubmitting = false,
    this.searchQuery = '',
    this.nextSkip = 0,
    this.totalRemote = 0,
    this.hasMore = true,
    this.error,
  });

  final List<Contact> contacts;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isSearching;
  final bool isSubmitting;
  final String searchQuery;
  final int nextSkip;
  final int totalRemote;
  final bool hasMore;
  final Failure? error;

  bool get hasCachedData => contacts.isNotEmpty;
  bool get isSearchActive => searchQuery.trim().isNotEmpty;
  bool get isEmpty => !isInitialLoading && contacts.isEmpty && error == null;

  /// Only show a full-screen error when there are no cached contacts to display.
  bool get showFullScreenError =>
      !isInitialLoading && contacts.isEmpty && error != null;

  /// Show a non-blocking inline banner when an error occurs while cached data exists.
  bool get showInlineError => contacts.isNotEmpty && error != null;

  PaginationState get pagination => PaginationState(
    nextSkip: nextSkip,
    totalRemote: totalRemote,
    hasMore: hasMore,
    isLoadingMore: isLoadingMore,
  );

  ContactsState copyWith({
    List<Contact>? contacts,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isSearching,
    bool? isSubmitting,
    String? searchQuery,
    int? nextSkip,
    int? totalRemote,
    bool? hasMore,
    Failure? error,
    bool clearError = false,
  }) {
    return ContactsState(
      contacts: contacts ?? this.contacts,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isSearching: isSearching ?? this.isSearching,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      searchQuery: searchQuery ?? this.searchQuery,
      nextSkip: nextSkip ?? this.nextSkip,
      totalRemote: totalRemote ?? this.totalRemote,
      hasMore: hasMore ?? this.hasMore,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
