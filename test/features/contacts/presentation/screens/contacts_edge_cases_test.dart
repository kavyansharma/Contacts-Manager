import 'dart:async';

import 'package:contacts_manager/core/constants/app_constants.dart';
import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:contacts_manager/features/sync/domain/sync_operation.dart';
import 'package:contacts_manager/features/sync/domain/sync_repository.dart';
import 'package:contacts_manager/features/sync/presentation/sync_providers.dart';
import 'package:contacts_manager/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

class _MockConnectivityService extends Mock implements ConnectivityService {}

class _MockSyncRepository extends Mock implements SyncRepository {}

Contact _sampleContact({
  String localId = 'remote_1',
  int? remoteId = 1,
  String firstName = 'Emily',
  String lastName = 'Johnson',
  String email = 'emily.johnson@example.com',
  String phone = '+1 555-0101',
  SyncStatus syncStatus = SyncStatus.synced,
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    phone: phone,
    syncStatus: syncStatus,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late _MockContactsRepository mockRepository;
  late _MockConnectivityService mockConnectivity;
  late _MockSyncRepository mockSyncRepository;
  late StreamController<List<Contact>> contactsController;

  setUpAll(() {
    registerFallbackValue(_sampleContact());
  });

  setUp(() {
    mockRepository = _MockContactsRepository();
    mockConnectivity = _MockConnectivityService();
    mockSyncRepository = _MockSyncRepository();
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
    when(() => mockSyncRepository.processQueue()).thenAnswer((_) async {});
    when(
      () => mockSyncRepository.retryFailedOperations(),
    ).thenAnswer((_) async {});
  });

  tearDown(() async {
    await contactsController.close();
  });

  Widget buildApp({SyncSummary summary = const SyncSummary()}) {
    return ProviderScope(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepository),
        connectivityServiceProvider.overrideWithValue(mockConnectivity),
        syncRepositoryProvider.overrideWithValue(mockSyncRepository),
        syncSummaryProvider.overrideWith((_) => Stream.value(summary)),
      ],
      child: const ContactsManagerApp(),
    );
  }

  group('Phase 8 UI & Navigation Edge Cases', () {
    testWidgets(
      'edit contact screen pre-fills details, saves update, and pops back',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final contact = _sampleContact();
        when(
          () => mockRepository.watchContactById('remote_1'),
        ).thenAnswer((_) => Stream.value(contact));
        when(() => mockRepository.updateContact(any())).thenAnswer(
          (invocation) async => invocation.positionalArguments.first as Contact,
        );

        await tester.pumpWidget(buildApp());
        contactsController.add([contact]);
        await tester.pumpAndSettle();

        // Home -> Details -> Edit
        await tester.tap(find.text('Emily Johnson'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('edit_contact_appbar_button')));
        await tester.pumpAndSettle();

        expect(find.text('Edit Contact'), findsOneWidget);
        expect(find.text('Emily'), findsOneWidget);
        expect(find.text('Johnson'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('contact_first_name_field')),
          'Emilia',
        );
        await tester.drag(
          find.byType(SingleChildScrollView),
          const Offset(0, -600),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('contact_submit_button')));
        await tester.pumpAndSettle();

        verify(() => mockRepository.updateContact(any())).called(1);
        expect(find.text('Contact Details'), findsOneWidget);
        expect(find.text('Emilia Johnson updated'), findsOneWidget);
      },
    );

    testWidgets('prevents duplicate submissions while Save is in flight', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final completer = Completer<Contact>();
      when(
        () => mockRepository.createContact(any()),
      ).thenAnswer((_) => completer.future);

      await tester.pumpWidget(buildApp());
      contactsController.add(const []);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('add_contact_fab')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('contact_first_name_field')),
        'Grace',
      );
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('contact_submit_button'));
      await tester.tap(submitBtn);
      await tester.pump();
      // Second tap while submission is still in progress must be ignored.
      await tester.tap(submitBtn, warnIfMissed: false);
      await tester.pump();

      completer.complete(
        _sampleContact(localId: 'local_1', firstName: 'Grace'),
      );
      await tester.pumpAndSettle();

      verify(() => mockRepository.createContact(any())).called(1);
    });

    testWidgets(
      'renders SyncStatusBanner for failed changes and triggers manual retry',
      (tester) async {
        await tester.pumpWidget(
          buildApp(summary: const SyncSummary(failedCount: 2)),
        );
        contactsController.add([_sampleContact(syncStatus: SyncStatus.failed)]);
        await tester.pumpAndSettle();

        expect(find.text('2 changes failed to sync.'), findsOneWidget);
        await tester.tap(find.byKey(const Key('retry_failed_sync_button')));
        await tester.pump();

        verify(() => mockSyncRepository.retryFailedOperations()).called(1);
      },
    );

    testWidgets(
      'renders OfflineBanner and full-screen error with Retry when offline & empty',
      (tester) async {
        when(() => mockConnectivity.isConnected).thenAnswer((_) async => false);

        await tester.pumpWidget(buildApp());
        contactsController.add(const []);
        await tester.pumpAndSettle();

        expect(find.text('Offline'), findsOneWidget);
        expect(
          find.text('You are offline. Showing locally saved contacts.'),
          findsOneWidget,
        );
        expect(find.text('Unable to load contacts'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
      },
    );

    testWidgets(
      'renders inline error banner without hiding cached contacts on API failure',
      (tester) async {
        when(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 0),
        ).thenThrow(const ServerException('Server down', statusCode: 503));

        await tester.pumpWidget(buildApp());
        contactsController.add([_sampleContact()]);
        await tester.pumpAndSettle();

        expect(find.text('Emily Johnson'), findsOneWidget);
        expect(find.text('Server down'), findsOneWidget);
      },
    );

    testWidgets(
      'handles small screen, large text scaling, long names/emails, and back navigation without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final longContact = _sampleContact(
          firstName: 'Bartholomew Maximilian',
          lastName: 'Montgomery-Fitzwilliam-Featherstonehaugh',
          email:
              'bartholomew.maximilian.montgomery@very-long-enterprise-domain.example.com',
          phone: '+44 20 7946 0958',
        );
        when(
          () => mockRepository.watchContactById('remote_1'),
        ).thenAnswer((_) => Stream.value(longContact));

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: buildApp(),
          ),
        );
        contactsController.add([longContact]);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.textContaining('Bartholomew'), findsOneWidget);

        // Navigate to details and back
        await tester.tap(find.textContaining('Bartholomew').first);
        await tester.pumpAndSettle();
        expect(find.text('Contact Details'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text(AppConstants.appName), findsOneWidget);
      },
    );
  });
}
