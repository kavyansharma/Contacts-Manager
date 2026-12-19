import 'dart:async';

import 'package:contacts_manager/core/constants/app_constants.dart';
import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/core/errors/failures.dart';
import 'package:contacts_manager/core/network/connectivity_service.dart';
import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:contacts_manager/features/contacts/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockContactsRepository extends Mock implements ContactsRepository {}

class MockConnectivityService extends Mock implements ConnectivityService {}

Contact _sampleContact({
  String localId = 'remote_1',
  int? remoteId = 1,
  String firstName = 'Emily',
  String lastName = 'Johnson',
  String email = 'emily@example.com',
  SyncStatus syncStatus = SyncStatus.synced,
}) {
  return Contact(
    localId: localId,
    remoteId: remoteId,
    firstName: firstName,
    lastName: lastName,
    email: email,
    syncStatus: syncStatus,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  late MockContactsRepository mockRepository;
  late MockConnectivityService mockConnectivity;
  late StreamController<List<Contact>> contactsStreamController;
  late StreamController<bool> connectivityStreamController;

  setUpAll(() {
    registerFallbackValue(_sampleContact());
  });

  setUp(() {
    mockRepository = MockContactsRepository();
    mockConnectivity = MockConnectivityService();
    contactsStreamController = StreamController<List<Contact>>.broadcast();
    connectivityStreamController = StreamController<bool>.broadcast();

    when(() => mockConnectivity.isConnected).thenAnswer((_) async => true);
    when(
      () => mockConnectivity.onConnectivityChanged,
    ).thenAnswer((_) => connectivityStreamController.stream);

    when(
      () => mockRepository.watchContacts(query: any(named: 'query')),
    ).thenAnswer((_) => contactsStreamController.stream);

    when(
      () => mockRepository.fetchRemotePage(
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
      ),
    ).thenAnswer(
      (_) async => const RemotePageResult(
        fetchedCount: 20,
        total: 45,
        skip: 0,
        limit: 20,
      ),
    );
  });

  tearDown(() async {
    await contactsStreamController.close();
    await connectivityStreamController.close();
  });

  ProviderContainer createContainer() {
    final container = ProviderContainer(
      overrides: [
        contactsRepositoryProvider.overrideWithValue(mockRepository),
        connectivityServiceProvider.overrideWithValue(mockConnectivity),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> flushMicrotasks() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  group('ContactsNotifier', () {
    test('exposes expected initial state before async streams resolve', () {
      final container = createContainer();

      final initialState = container.read(contactsProvider);

      expect(initialState.contacts, isEmpty);
      expect(initialState.isInitialLoading, isTrue);
      expect(initialState.isRefreshing, isFalse);
      expect(initialState.isLoadingMore, isFalse);
      expect(initialState.nextSkip, 0);
      expect(initialState.hasMore, isTrue);
      expect(initialState.error, isNull);
    });

    test(
      'loads cached contacts from SQLite stream and observes updates',
      () async {
        final container = createContainer();
        // Keep provider alive during async updates.
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        final firstContact = _sampleContact();
        contactsStreamController.add([firstContact]);
        await flushMicrotasks();

        var state = container.read(contactsProvider);
        expect(state.contacts, [firstContact]);
        expect(state.isInitialLoading, isFalse);

        final secondContact = _sampleContact(
          localId: 'remote_2',
          remoteId: 2,
          firstName: 'Michael',
        );
        contactsStreamController.add([firstContact, secondContact]);
        await flushMicrotasks();

        state = container.read(contactsProvider);
        expect(state.contacts.length, 2);
        expect(state.contacts.last.firstName, 'Michael');
      },
    );

    test(
      'paginates with limit 20, advances offset, and resets on refresh',
      () async {
        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        await flushMicrotasks();

        // Page 1 completed via loadInitial
        var pagination = container.read(paginationStateProvider);
        expect(pagination.nextSkip, 20);
        expect(pagination.totalRemote, 45);
        expect(pagination.hasMore, isTrue);

        // Page 2 (skip: 20)
        when(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 20),
        ).thenAnswer(
          (_) async => const RemotePageResult(
            fetchedCount: 20,
            total: 45,
            skip: 20,
            limit: 20,
          ),
        );

        await container.read(contactsProvider.notifier).loadMore();
        pagination = container.read(paginationStateProvider);
        expect(pagination.nextSkip, 40);
        expect(pagination.hasMore, isTrue);

        // Page 3 (final page, skip: 40, fetched: 5)
        when(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 40),
        ).thenAnswer(
          (_) async => const RemotePageResult(
            fetchedCount: 5,
            total: 45,
            skip: 40,
            limit: 20,
          ),
        );

        await container.read(contactsProvider.notifier).loadMore();
        pagination = container.read(paginationStateProvider);
        expect(pagination.nextSkip, 45);
        expect(pagination.hasMore, isFalse);

        // Further loadMore calls do nothing when hasMore is false
        await container.read(contactsProvider.notifier).loadMore();
        verify(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 40),
        ).called(1);

        // Refresh resets pagination to skip 0
        await container.read(contactsProvider.notifier).refresh();
        pagination = container.read(paginationStateProvider);
        expect(pagination.nextSkip, 20);
        expect(pagination.hasMore, isTrue);
      },
    );

    test(
      'prevents duplicate concurrent loadMore pagination requests',
      () async {
        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        await flushMicrotasks();

        final completer = Completer<RemotePageResult>();
        when(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 20),
        ).thenAnswer((_) => completer.future);

        final notifier = container.read(contactsProvider.notifier);
        final firstCall = notifier.loadMore();
        final secondCall = notifier.loadMore();

        await flushMicrotasks();
        expect(container.read(contactsProvider).isLoadingMore, isTrue);

        completer.complete(
          const RemotePageResult(
            fetchedCount: 20,
            total: 45,
            skip: 20,
            limit: 20,
          ),
        );
        await Future.wait([firstCall, secondCall]);

        verify(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 20),
        ).called(1);
        expect(container.read(contactsProvider).isLoadingMore, isFalse);
      },
    );

    test(
      'debounces search input by ~350ms and avoids intermediate API calls',
      () async {
        when(() => mockRepository.searchRemote(any())).thenAnswer((_) async {});

        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);
        await flushMicrotasks();

        final notifier = container.read(contactsProvider.notifier);
        notifier.onSearchChanged('E');
        await Future<void>.delayed(const Duration(milliseconds: 100));
        notifier.onSearchChanged('Em');
        await Future<void>.delayed(const Duration(milliseconds: 100));
        notifier.onSearchChanged('Emily');

        expect(container.read(searchQueryProvider), 'Emily');
        verifyNever(() => mockRepository.searchRemote(any()));

        await Future<void>.delayed(
          AppConstants.searchDebounceDuration +
              const Duration(milliseconds: 80),
        );

        verify(() => mockRepository.watchContacts(query: 'Emily')).called(1);
        verify(() => mockRepository.searchRemote('Emily')).called(1);
        verifyNever(() => mockRepository.searchRemote('E'));
        verifyNever(() => mockRepository.searchRemote('Em'));
        expect(container.read(contactsProvider).isSearching, isFalse);
      },
    );

    test(
      'ignores outdated search responses when a newer search supersedes them',
      () async {
        final slowOldSearch = Completer<void>();
        final fastNewSearch = Completer<void>();

        when(
          () => mockRepository.searchRemote('old'),
        ).thenAnswer((_) => slowOldSearch.future);
        when(
          () => mockRepository.searchRemote('new'),
        ).thenAnswer((_) => fastNewSearch.future);

        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);
        await flushMicrotasks();

        final notifier = container.read(contactsProvider.notifier);

        // Start first search and let debounce fire
        notifier.onSearchChanged('old');
        await Future<void>.delayed(
          AppConstants.searchDebounceDuration +
              const Duration(milliseconds: 50),
        );

        // Start second search before the first remote call finishes
        notifier.onSearchChanged('new');
        await Future<void>.delayed(
          AppConstants.searchDebounceDuration +
              const Duration(milliseconds: 50),
        );

        // Newer search completes cleanly
        fastNewSearch.complete();
        await flushMicrotasks();
        expect(container.read(contactsProvider).isSearching, isFalse);
        expect(container.read(contactsProvider).error, isNull);

        // Older search later fails — must be ignored and NOT overwrite newer state
        slowOldSearch.completeError(const ServerException('Stale failure'));
        await flushMicrotasks();

        expect(container.read(contactsProvider).searchQuery, 'new');
        expect(container.read(contactsProvider).error, isNull);
      },
    );

    test(
      'supports create, update, and delete contact operations locally',
      () async {
        final created = _sampleContact(
          localId: 'local_1',
          remoteId: null,
          firstName: 'Ada',
          lastName: 'Lovelace',
          syncStatus: SyncStatus.pending,
        );

        when(
          () => mockRepository.createContact(any()),
        ).thenAnswer((_) async => created);
        when(
          () => mockRepository.updateContact(any()),
        ).thenAnswer((_) async => created.copyWith(firstName: 'Augusta'));
        when(
          () => mockRepository.deleteContact('local_1'),
        ).thenAnswer((_) async {});

        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);
        await flushMicrotasks();

        final notifier = container.read(contactsProvider.notifier);

        final saved = await notifier.createContact(
          firstName: 'Ada',
          lastName: 'Lovelace',
          email: 'ada@example.com',
        );
        expect(saved, isNotNull);
        expect(saved!.firstName, 'Ada');
        verify(() => mockRepository.createContact(any())).called(1);

        final updated = await notifier.updateContact(
          saved.copyWith(firstName: 'Augusta'),
        );
        expect(updated!.firstName, 'Augusta');
        verify(() => mockRepository.updateContact(any())).called(1);

        final deleted = await notifier.deleteContact('local_1');
        expect(deleted, isTrue);
        verify(() => mockRepository.deleteContact('local_1')).called(1);
      },
    );

    test(
      'shows inline error and preserves cached contacts when remote fails',
      () async {
        final cached = [_sampleContact()];
        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        contactsStreamController.add(cached);
        await flushMicrotasks();

        when(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 0),
        ).thenThrow(
          const ServerException('Service unavailable', statusCode: 503),
        );

        await container.read(contactsProvider.notifier).refresh();

        final state = container.read(contactsProvider);
        expect(state.contacts, cached);
        expect(state.error, isA<ServerFailure>());
        expect(state.showFullScreenError, isFalse);
        expect(state.showInlineError, isTrue);
        expect(container.read(contactsErrorProvider), isA<ServerFailure>());
      },
    );

    test(
      'surfaces CacheFailure when local SQLite stream emits an error',
      () async {
        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        // Allow initial load to complete, then emit a local SQLite stream error.
        await flushMicrotasks();

        contactsStreamController.addError(
          const CacheException('DB read failed'),
        );
        await flushMicrotasks();

        final state = container.read(contactsProvider);
        expect(state.error, isA<CacheFailure>());
        expect(state.showFullScreenError, isTrue);
      },
    );

    test(
      'handles offline startup and offline search without calling remote API',
      () async {
        when(() => mockConnectivity.isConnected).thenAnswer((_) async => false);

        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        final cached = [_sampleContact()];
        contactsStreamController.add(cached);
        await flushMicrotasks();

        // Offline startup must not call remote API and keeps cached contacts
        verifyNever(
          () => mockRepository.fetchRemotePage(
            limit: any(named: 'limit'),
            skip: any(named: 'skip'),
          ),
        );
        expect(container.read(contactsProvider).contacts, cached);
        expect(container.read(contactsProvider).isInitialLoading, isFalse);

        // Offline search filters locally via SQLite stream and skips searchRemote
        container.read(contactsProvider.notifier).onSearchChanged('Emily');
        await Future<void>.delayed(
          AppConstants.searchDebounceDuration +
              const Duration(milliseconds: 50),
        );

        verify(() => mockRepository.watchContacts(query: 'Emily')).called(1);
        verifyNever(() => mockRepository.searchRemote(any()));
        expect(container.read(contactsProvider).isSearching, isFalse);
      },
    );

    test(
      'preserves cached contacts and nextSkip on loadMore network failure',
      () async {
        final cached = [_sampleContact()];
        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);

        contactsStreamController.add(cached);
        await flushMicrotasks();
        expect(container.read(contactsProvider).nextSkip, 20);

        when(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 20),
        ).thenThrow(const NetworkException('Dropped mid-scroll'));

        await container.read(contactsProvider.notifier).loadMore();

        final state = container.read(contactsProvider);
        expect(state.contacts, cached);
        expect(state.nextSkip, 20);
        expect(state.isLoadingMore, isFalse);
        expect(state.error, isA<NetworkFailure>());
        expect(state.showInlineError, isTrue);
        expect(state.showFullScreenError, isFalse);
      },
    );

    test(
      'refresh while search is active re-runs searchRemote instead of fetchRemotePage',
      () async {
        when(() => mockRepository.searchRemote('Ada')).thenAnswer((_) async {});

        final container = createContainer();
        final sub = container.listen(contactsProvider, (_, _) {});
        addTearDown(sub.close);
        await flushMicrotasks();

        final notifier = container.read(contactsProvider.notifier);
        notifier.onSearchChanged('Ada');
        await Future<void>.delayed(
          AppConstants.searchDebounceDuration +
              const Duration(milliseconds: 50),
        );

        await notifier.refresh();

        verify(() => mockRepository.searchRemote('Ada')).called(2);
        verify(
          () => mockRepository.fetchRemotePage(limit: 20, skip: 0),
        ).called(1);
      },
    );
  });

  group('Auxiliary Riverpod 3 providers', () {
    test('contactDetailProvider streams contact by localId', () async {
      final contact = _sampleContact(localId: 'remote_42', remoteId: 42);
      when(
        () => mockRepository.watchContactById('remote_42'),
      ).thenAnswer((_) => Stream.value(contact));

      final container = createContainer();
      final sub = container.listen(
        contactDetailProvider('remote_42'),
        (_, _) {},
      );
      addTearDown(sub.close);

      final result = await container.read(
        contactDetailProvider('remote_42').future,
      );

      expect(result, contact);
    });

    test(
      'connectivityStreamProvider and isOnlineProvider reflect connectivity changes',
      () async {
        final container = createContainer();
        final sub = container.listen(connectivityStreamProvider, (_, _) {});
        addTearDown(sub.close);

        await flushMicrotasks();
        expect(container.read(isOnlineProvider), isTrue);

        connectivityStreamController.add(false);
        await flushMicrotasks();
        expect(container.read(isOnlineProvider), isFalse);

        connectivityStreamController.add(true);
        await flushMicrotasks();
        expect(container.read(isOnlineProvider), isTrue);
      },
    );
  });
}
