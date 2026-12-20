import '../entities/contact.dart';
import '../repositories/contacts_repository.dart';

/// Watches contacts reactively from the local SQLite single source of truth.
final class WatchContactsUseCase {
  const WatchContactsUseCase(this._repository);

  final ContactsRepository _repository;

  Stream<List<Contact>> call({String query = ''}) {
    return _repository.watchContacts(query: query);
  }
}

/// Fetches a paginated batch of remote contacts and merges them into local storage.
final class FetchContactsPageUseCase {
  const FetchContactsPageUseCase(this._repository);

  final ContactsRepository _repository;

  Future<RemotePageResult> call({required int limit, required int skip}) {
    return _repository.fetchRemotePage(limit: limit, skip: skip);
  }
}
