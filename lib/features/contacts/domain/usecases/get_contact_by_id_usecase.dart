import '../entities/contact.dart';
import '../repositories/contacts_repository.dart';

/// Retrieves a single contact by its local identifier.
final class GetContactByIdUseCase {
  const GetContactByIdUseCase(this._repository);

  final ContactsRepository _repository;

  Future<Contact?> call(String localId) {
    return _repository.getContactById(localId);
  }
}

/// Reactively observes a single contact from local storage by its local identifier.
final class WatchContactByIdUseCase {
  const WatchContactByIdUseCase(this._repository);

  final ContactsRepository _repository;

  Stream<Contact?> call(String localId) {
    return _repository.watchContactById(localId);
  }
}
