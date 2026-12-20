import '../repositories/contacts_repository.dart';

/// Deletes a contact locally and enqueues or cancels remote synchronization.
final class DeleteContactUseCase {
  const DeleteContactUseCase(this._repository);

  final ContactsRepository _repository;

  Future<void> call(String localId) {
    return _repository.deleteContact(localId);
  }
}
