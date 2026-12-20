import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/contact.dart';
import 'contacts_notifier.dart';
import 'contacts_state.dart';
import 'contacts_usecase_providers.dart';

export '../../../../core/network/connectivity_providers.dart';
export '../../data/repositories/contacts_repository_impl.dart'
    show contactsRepositoryProvider;
export 'contacts_notifier.dart';
export 'contacts_state.dart';
export 'contacts_usecase_providers.dart';

/// Watches a single contact from SQLite by its [localId].
final contactDetailProvider = StreamProvider.family<Contact?, String>((
  ref,
  localId,
) {
  final watchContactById = ref.watch(watchContactByIdUseCaseProvider);
  return watchContactById(localId);
});

/// Selects only the active search query string to minimize widget rebuilds.
final searchQueryProvider = Provider<String>((ref) {
  return ref.watch(contactsProvider.select((state) => state.searchQuery));
});

/// Selects only pagination metadata for infinite scroll indicators.
final paginationStateProvider = Provider<PaginationState>((ref) {
  return ref.watch(contactsProvider.select((state) => state.pagination));
});

/// Selects only the current error [Failure] for banners / snackbars.
final contactsErrorProvider = Provider<Failure?>((ref) {
  return ref.watch(contactsProvider.select((state) => state.error));
});
