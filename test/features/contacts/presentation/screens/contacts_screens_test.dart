import 'dart:async';

import 'package:contacts_manager/core/constants/app_constants.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:contacts_manager/features/sync/domain/sync_operation.dart';
import 'package:contacts_manager/features/sync/presentation/sync_providers.dart';
import 'package:contacts_manager/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

Contact _contact({
  String localId = 'remote_1',
  int? remoteId = 1,
  String firstName = 'Emily',
  String lastName = 'Johnson',
  String email = 'emily.johnson@example.com',
  String phone = '+1 555-0101',
  String address = '626 Main Street',
  String city = 'Phoenix',
  String companyName = 'Acme Corp',
  String companyTitle = 'Engineering Manager',
  SyncStatus syncStatus = SyncStatus.synced,
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    phone: phone,
    address: address,
    city: city,
    companyName: companyName,
    companyTitle: companyTitle,
    syncStatus: syncStatus,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late MockContactsRepository mockRepository;
  late MockConnectivityService mockConnectivity;
  late StreamController<List<Contact>> contactsController;

  setUpAll(() {
    registerFallbackValue(_contact());
  });

  setUp(() {
    mockRepository = MockContactsRepository();
    mockConnectivity = MockConnectivityService();
    contactsController = StreamController<List<Contact>>.broadcast();

    when(() => mockConnectivity.isConnected).thenAnswer((_) async => true);
    when(
      () => mockConnectivity.onConnectivityChanged,
    ).thenAnswer((_) => const Stream<bool>.empty());
    when(
      () => mockRepository.watchContacts(query: any(named: 'query')),
    ).thenAnswer((_) => contactsController.stream);
    when(
      () => mockRepository.fetchRemotePage(
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
      ),
    ).thenAnswer(
      (_) async =>
          const RemotePageResult(fetchedCount: 0, total: 0, skip: 0, limit: 20),
    );
    when(() => mockRepository.searchRemote(any())).thenAnswer((_) async {});
  });

  tearDown(() async {
    await contactsController.close();
  });

  Widget buildTestApp() {
    return ProviderScope(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepository),
        connectivityServiceProvider.overrideWithValue(mockConnectivity),
        syncSummaryProvider.overrideWith(
          (_) => Stream.value(const SyncSummary()),
        ),
      ],
      child: const ContactsManagerApp(),
    );
  }

  group('Contacts UI Screens & Navigation', () {
    testWidgets('renders home screen with title, search bar, and FAB', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      contactsController.add(const []);
      await tester.pumpAndSettle();

      expect(find.text(AppConstants.appName), findsOneWidget);
      expect(find.byKey(const Key('contacts_search_field')), findsOneWidget);
      expect(find.byKey(const Key('add_contact_fab')), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
    });

    testWidgets('renders contact list items with details and sync badges', (
      tester,
    ) async {
      final contacts = [
        _contact(
          localId: 'remote_1',
          firstName: 'Emily',
          lastName: 'Johnson',
          email: 'emily@example.com',
          phone: '+1 555-0101',
          syncStatus: SyncStatus.synced,
        ),
        _contact(
          localId: 'local_2',
          remoteId: null,
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: 'ada@example.com',
          phone: '+1 555-0202',
          syncStatus: SyncStatus.pending,
        ),
      ];

      await tester.pumpWidget(buildTestApp());
      contactsController.add(contacts);
      await tester.pumpAndSettle();

      expect(find.text('2 contacts'), findsOneWidget);
      expect(find.text('Emily Johnson'), findsOneWidget);
      expect(find.text('emily@example.com'), findsOneWidget);
      expect(find.text('+1 555-0101'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);
      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
    });

    testWidgets('renders empty state when no contacts exist', (tester) async {
      await tester.pumpWidget(buildTestApp());
      contactsController.add(const []);
      await tester.pumpAndSettle();

      expect(find.text('No contacts yet'), findsOneWidget);
      expect(
        find.text('Add your first contact or pull down to refresh.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'search input triggers debounced query and clear button resets',
      (tester) async {
        await tester.pumpWidget(buildTestApp());
        contactsController.add([_contact()]);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('contacts_search_field')),
          'Emily',
        );
        await tester.pump();
        expect(find.byKey(const Key('clear_search_button')), findsOneWidget);

        await tester.pump(
          AppConstants.searchDebounceDuration +
              const Duration(milliseconds: 50),
        );
        verify(() => mockRepository.watchContacts(query: 'Emily')).called(1);
        verify(() => mockRepository.searchRemote('Emily')).called(1);

        await tester.tap(find.byKey(const Key('clear_search_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('clear_search_button')), findsNothing);
      },
    );

    testWidgets('add contact form validates required name, email, and phone', (
      tester,
    ) async {
      when(() => mockRepository.createContact(any())).thenAnswer(
        (invocation) async => invocation.positionalArguments.first as Contact,
      );

      await tester.pumpWidget(buildTestApp());
      contactsController.add(const []);
      await tester.pumpAndSettle();

      // Open Add Contact screen
      await tester.tap(find.byKey(const Key('add_contact_fab')));
      await tester.pumpAndSettle();

      expect(find.text('Add Contact'), findsOneWidget);

      // Submit empty form -> Name is required
      final submitButton = find.byKey(const Key('contact_submit_button'));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitButton);
      await tester.pumpAndSettle();
      expect(find.text('Name is required.'), findsOneWidget);

      // Enter invalid email and invalid phone
      await tester.enterText(
        find.byKey(const Key('contact_first_name_field')),
        'Grace',
      );
      await tester.enterText(
        find.byKey(const Key('contact_email_field')),
        'not-an-email',
      );
      await tester.enterText(
        find.byKey(const Key('contact_phone_field')),
        '123',
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Enter a valid phone number.'), findsOneWidget);
      verifyNever(() => mockRepository.createContact(any()));

      // Fix fields and submit successfully
      await tester.enterText(
        find.byKey(const Key('contact_last_name_field')),
        'Hopper',
      );
      await tester.enterText(
        find.byKey(const Key('contact_email_field')),
        'grace@navy.mil',
      );
      await tester.enterText(
        find.byKey(const Key('contact_phone_field')),
        '+1 555-0199',
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      verify(() => mockRepository.createContact(any())).called(1);
      expect(find.text('Grace Hopper saved'), findsOneWidget);
    });

    testWidgets(
      'navigates to contact details and handles delete confirmation',
      (tester) async {
        final contact = _contact();
        when(
          () => mockRepository.watchContactById('remote_1'),
        ).thenAnswer((_) => Stream.value(contact));
        when(
          () => mockRepository.deleteContact('remote_1'),
        ).thenAnswer((_) async {});

        await tester.pumpWidget(buildTestApp());
        contactsController.add([contact]);
        await tester.pumpAndSettle();

        // Tap contact card to open detail screen
        await tester.tap(find.text('Emily Johnson'));
        await tester.pumpAndSettle();

        expect(find.text('Contact Details'), findsOneWidget);
        expect(find.text('Emily Johnson'), findsOneWidget);
        expect(find.text('emily.johnson@example.com'), findsOneWidget);
        expect(find.text('+1 555-0101'), findsOneWidget);
        expect(find.text('Acme Corp'), findsOneWidget);
        expect(find.text('Engineering Manager'), findsWidgets);
        await tester.scrollUntilVisible(
          find.text('626 Main Street, Phoenix'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('626 Main Street, Phoenix'), findsOneWidget);

        // Tap Delete -> confirmation dialog appears
        await tester.tap(find.byKey(const Key('delete_contact_appbar_button')));
        await tester.pumpAndSettle();
        expect(find.text('Delete Contact'), findsOneWidget);

        // Cancel does NOT delete
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        verifyNever(() => mockRepository.deleteContact(any()));

        // Tap Delete again and confirm
        await tester.tap(find.byKey(const Key('delete_contact_appbar_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm_delete_button')));
        await tester.pumpAndSettle();

        verify(() => mockRepository.deleteContact('remote_1')).called(1);
        expect(find.text(AppConstants.appName), findsOneWidget);
      },
    );
  });
}
