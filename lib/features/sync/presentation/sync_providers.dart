import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/connectivity_service.dart';
import '../../contacts/data/datasources/local/contacts_database.dart';
import '../../contacts/data/datasources/local/contacts_local_datasource.dart';
import '../../contacts/data/datasources/remote/contacts_remote_datasource.dart';
import '../data/sync_queue_local_datasource.dart';
import '../data/sync_worker.dart';
import '../domain/sync_contacts_usecase.dart';
import '../domain/sync_operation.dart';
import '../domain/sync_repository.dart';

/// Riverpod provider for [SyncQueueLocalDataSource] using the shared [ContactsDatabase].
final syncQueueLocalDataSourceProvider = Provider<SyncQueueLocalDataSource>((
  ref,
) {
  final database = ref.watch(contactsDatabaseProvider);
  return SyncQueueLocalDataSource(database);
});

/// Riverpod provider for the singleton [SyncWorker], which automatically listens
/// for connectivity restoration and processes the persistent SQLite sync queue.
final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  final queueDataSource = ref.watch(syncQueueLocalDataSourceProvider);
  final localDataSource = ref.watch(contactsLocalDataSourceProvider);
  final remoteDataSource = ref.watch(contactsRemoteDataSourceProvider);
  final connectivityService = ref.watch(connectivityServiceProvider);

  final worker = SyncWorker(
    queueDataSource: queueDataSource,
    localDataSource: localDataSource,
    remoteDataSource: remoteDataSource,
    connectivityService: connectivityService,
  )..startListening();

  ref.onDispose(worker.dispose);
  return worker;
});

/// Riverpod provider exposing [SyncContactsUseCase].
final syncContactsUseCaseProvider = Provider<SyncContactsUseCase>((ref) {
  return SyncContactsUseCase(ref.watch(syncRepositoryProvider));
});

/// Reactive [SyncSummary] stream exposing pending/failed counts and sync activity.
final syncSummaryProvider = StreamProvider<SyncSummary>((ref) {
  final syncRepository = ref.watch(syncRepositoryProvider);
  return syncRepository.watchSyncSummary();
});
