import '../repositories/contacts_repository.dart';

/// Searches contacts remotely and merges matching records into local storage.
final class SearchContactsUseCase {
  const SearchContactsUseCase(this._repository);

  final ContactsRepository _repository;

  Future<void> call(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return Future<void>.value();
    return _repository.searchRemote(trimmed);
  }
}
