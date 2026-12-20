import '../entities/contact.dart';
import '../repositories/contacts_repository.dart';

/// Updates an existing contact locally and enqueues/coalesces synchronization.
final class UpdateContactUseCase {
  const UpdateContactUseCase(this._repository);

  final ContactsRepository _repository;

  Future<Contact> call(Contact contact) {
    return _repository.updateContact(contact);
  }
}
