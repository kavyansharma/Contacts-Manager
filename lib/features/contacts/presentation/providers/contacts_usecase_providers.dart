import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/contacts_repository_impl.dart';
import '../../domain/usecases/create_contact_usecase.dart';
import '../../domain/usecases/delete_contact_usecase.dart';
import '../../domain/usecases/get_contact_by_id_usecase.dart';
import '../../domain/usecases/get_contacts_usecase.dart';
import '../../domain/usecases/search_contacts_usecase.dart';
import '../../domain/usecases/update_contact_usecase.dart';

/// Riverpod providers exposing pure-Dart contacts domain use cases.
final watchContactsUseCaseProvider = Provider<WatchContactsUseCase>((ref) {
  return WatchContactsUseCase(ref.watch(contactsRepositoryProvider));
});

final fetchContactsPageUseCaseProvider = Provider<FetchContactsPageUseCase>((
  ref,
) {
  return FetchContactsPageUseCase(ref.watch(contactsRepositoryProvider));
});

final searchContactsUseCaseProvider = Provider<SearchContactsUseCase>((ref) {
  return SearchContactsUseCase(ref.watch(contactsRepositoryProvider));
});

final getContactByIdUseCaseProvider = Provider<GetContactByIdUseCase>((ref) {
  return GetContactByIdUseCase(ref.watch(contactsRepositoryProvider));
});

final watchContactByIdUseCaseProvider = Provider<WatchContactByIdUseCase>((
  ref,
) {
  return WatchContactByIdUseCase(ref.watch(contactsRepositoryProvider));
});

final createContactUseCaseProvider = Provider<CreateContactUseCase>((ref) {
  return CreateContactUseCase(ref.watch(contactsRepositoryProvider));
});

final updateContactUseCaseProvider = Provider<UpdateContactUseCase>((ref) {
  return UpdateContactUseCase(ref.watch(contactsRepositoryProvider));
});

final deleteContactUseCaseProvider = Provider<DeleteContactUseCase>((ref) {
  return DeleteContactUseCase(ref.watch(contactsRepositoryProvider));
});
