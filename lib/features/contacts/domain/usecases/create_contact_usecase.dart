import '../entities/contact.dart';
import '../repositories/contacts_repository.dart';

/// Persists a newly created contact locally and enqueues synchronization.
final class CreateContactUseCase {
  const CreateContactUseCase(this._repository);

  final ContactsRepository _repository;

  Future<Contact> call(Contact contact) {
    return _repository.createContact(contact);
  }
}
