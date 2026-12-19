import 'package:contacts_manager/core/constants/app_constants.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:contacts_manager/features/sync/domain/sync_operation.dart';
import 'package:contacts_manager/features/sync/presentation/sync_providers.dart';
import 'package:contacts_manager/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockContactsRepository extends Mock implements ContactsRepository {}

class _MockConnectivityService extends Mock implements ConnectivityService {}

void main() {
  testWidgets('ContactsManagerApp renders ContactsHomeScreen on launch', (
    tester,
  ) async {
    final mockRepo = _MockContactsRepository();
    final mockConnectivity = _MockConnectivityService();

    when(() => mockConnectivity.isConnected).thenAnswer((_) async => true);
    when(
      () => mockConnectivity.onConnectivityChanged,
    ).thenAnswer((_) => const Stream<bool>.empty());
    when(
      () => mockRepo.watchContacts(query: any(named: 'query')),
    ).thenAnswer((_) => Stream.value(const []));
    when(
      () => mockRepo.fetchRemotePage(
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
      ),
    ).thenAnswer(
      (_) async =>
          const RemotePageResult(fetchedCount: 0, total: 0, skip: 0, limit: 20),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsRepositoryProvider.overrideWithValue(mockRepo),
          connectivityServiceProvider.overrideWithValue(mockConnectivity),
          syncSummaryProvider.overrideWith(
            (_) => Stream.value(const SyncSummary()),
          ),
        ],
        child: const ContactsManagerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConstants.appName), findsOneWidget);
  });
}
