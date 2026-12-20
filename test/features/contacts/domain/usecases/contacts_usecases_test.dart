import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/create_contact_usecase.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/delete_contact_usecase.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/get_contact_by_id_usecase.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/get_contacts_usecase.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/search_contacts_usecase.dart';
import 'package:contacts_manager/features/contacts/domain/usecases/update_contact_usecase.dart';
import 'package:contacts_manager/features/sync/domain/sync_contacts_usecase.dart';
import 'package:contacts_manager/features/sync/domain/sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

class _MockSyncRepository extends Mock implements SyncRepository {}

Contact _sampleContact({
  String localId = 'remote_1',
  int? remoteId = 1,
  String firstName = 'Emily',
  String lastName = 'Johnson',
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: 'emily@example.com',
    phone: '+1 555-0101',
    syncStatus: SyncStatus.synced,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late _MockContactsRepository mockContactsRepository;
  late _MockSyncRepository mockSyncRepository;

  setUpAll(() {
    registerFallbackValue(_sampleContact());
  });

  setUp(() {
    mockContactsRepository = _MockContactsRepository();
    mockSyncRepository = _MockSyncRepository();
  });

  group('Contacts domain use cases', () {
    test('WatchContactsUseCase delegates query to repository stream', () async {
      final expected = [_sampleContact()];
      when(
        () => mockContactsRepository.watchContacts(query: 'Emily'),
      ).thenAnswer((_) => Stream.value(expected));

      final useCase = WatchContactsUseCase(mockContactsRepository);
      final result = await useCase(query: 'Emily').first;

      expect(result, expected);
      verify(
        () => mockContactsRepository.watchContacts(query: 'Emily'),
      ).called(1);
    });

    test('FetchContactsPageUseCase delegates limit and skip', () async {
      const page = RemotePageResult(
        fetchedCount: 20,
        total: 100,
        skip: 20,
        limit: 20,
      );
      when(
        () => mockContactsRepository.fetchRemotePage(limit: 20, skip: 20),
      ).thenAnswer((_) async => page);

      final useCase = FetchContactsPageUseCase(mockContactsRepository);
      final result = await useCase(limit: 20, skip: 20);

      expect(result, page);
      verify(
        () => mockContactsRepository.fetchRemotePage(limit: 20, skip: 20),
      ).called(1);
    });

    test(
      'SearchContactsUseCase trims query and skips blank searches',
      () async {
        when(
          () => mockContactsRepository.searchRemote('Emily'),
        ).thenAnswer((_) async {});

        final useCase = SearchContactsUseCase(mockContactsRepository);
        await useCase('   ');
        verifyNever(() => mockContactsRepository.searchRemote(any()));

        await useCase('  Emily  ');
        verify(() => mockContactsRepository.searchRemote('Emily')).called(1);
      },
    );

    test(
      'GetContactByIdUseCase and WatchContactByIdUseCase delegate by localId',
      () async {
        final contact = _sampleContact(localId: 'remote_7', remoteId: 7);
        when(
          () => mockContactsRepository.getContactById('remote_7'),
        ).thenAnswer((_) async => contact);
        when(
          () => mockContactsRepository.watchContactById('remote_7'),
        ).thenAnswer((_) => Stream.value(contact));

        final getUseCase = GetContactByIdUseCase(mockContactsRepository);
        final watchUseCase = WatchContactByIdUseCase(mockContactsRepository);

        expect(await getUseCase('remote_7'), contact);
        expect(await watchUseCase('remote_7').first, contact);
        verify(
          () => mockContactsRepository.getContactById('remote_7'),
        ).called(1);
        verify(
          () => mockContactsRepository.watchContactById('remote_7'),
        ).called(1);
      },
    );

    test(
      'CreateContactUseCase, UpdateContactUseCase, and DeleteContactUseCase delegate CRUD',
      () async {
        final contact = _sampleContact(localId: 'local_1', remoteId: null);
        final updated = contact.copyWith(firstName: 'Emilia');

        when(
          () => mockContactsRepository.createContact(contact),
        ).thenAnswer((_) async => contact);
        when(
          () => mockContactsRepository.updateContact(updated),
        ).thenAnswer((_) async => updated);
        when(
          () => mockContactsRepository.deleteContact('local_1'),
        ).thenAnswer((_) async {});

        final createUseCase = CreateContactUseCase(mockContactsRepository);
        final updateUseCase = UpdateContactUseCase(mockContactsRepository);
        final deleteUseCase = DeleteContactUseCase(mockContactsRepository);

        expect(await createUseCase(contact), contact);
        expect(await updateUseCase(updated), updated);
        await deleteUseCase('local_1');

        verify(() => mockContactsRepository.createContact(contact)).called(1);
        verify(() => mockContactsRepository.updateContact(updated)).called(1);
        verify(() => mockContactsRepository.deleteContact('local_1')).called(1);
      },
    );
  });

  group('SyncContactsUseCase', () {
    test(
      'delegates queue processing and failed-operation retry to SyncRepository',
      () async {
        when(() => mockSyncRepository.processQueue()).thenAnswer((_) async {});
        when(
          () => mockSyncRepository.retryFailedOperations(),
        ).thenAnswer((_) async {});

        final useCase = SyncContactsUseCase(mockSyncRepository);
        await useCase();
        await useCase.retryFailed();

        verify(() => mockSyncRepository.processQueue()).called(1);
        verify(() => mockSyncRepository.retryFailedOperations()).called(1);
      },
    );
  });
}
