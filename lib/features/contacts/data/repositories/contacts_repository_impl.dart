import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sync/data/sync_queue_local_datasource.dart';
import '../../../sync/presentation/sync_providers.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_status.dart';
import '../../domain/repositories/contacts_repository.dart';
import '../datasources/local/contacts_local_datasource.dart';
import '../datasources/remote/contacts_remote_datasource.dart';

/// Offline-first implementation of [ContactsRepository].
///
/// The local SQLite database ([ContactsLocalDataSource]) is the single source of
/// truth. All local create, update, and delete mutations write immediately to
/// SQLite, enqueue coalesced operations in [SyncQueueLocalDataSource], and
/// trigger non-blocking background synchronization.
final class ContactsRepositoryImpl implements ContactsRepository {
  ContactsRepositoryImpl({
    required this._remoteDataSource,
    required this._localDataSource,
    SyncQueueLocalDataSource? syncQueueDataSource,
    this._onTriggerSync,
  }) : _syncQueue = syncQueueDataSource;

  final ContactsRemoteDataSource _remoteDataSource;
  final ContactsLocalDataSource _localDataSource;
  final SyncQueueLocalDataSource? _syncQueue;
  final Future<void> Function()? _onTriggerSync;

  void _triggerBackgroundSync() {
    final trigger = _onTriggerSync;
    if (trigger != null) {
      unawaited(trigger());
    }
  }

  @override
  Stream<List<Contact>> watchContacts({String query = ''}) {
    return _localDataSource.watchContacts(query: query);
  }

  @override
  Stream<Contact?> watchContactById(String localId) {
    return _localDataSource.watchContactById(localId);
  }

  @override
  Future<Contact?> getContactById(String localId) async {
    final local = await _localDataSource.getContactById(localId);
    if (local != null) return local;

    final remoteId = _parseRemoteId(localId);
    if (remoteId == null) return null;

    final dto = await _remoteDataSource.fetchUserById(remoteId);
    final contact = dto.toEntity();
    await _localDataSource.upsertRemoteContacts([contact]);
    return _localDataSource.getContactById(contact.localId);
  }

  @override
  Future<RemotePageResult> fetchRemotePage({
    required int limit,
    required int skip,
  }) async {
    final page = await _remoteDataSource.fetchUsers(limit: limit, skip: skip);
    final entities = page.users.map((dto) => dto.toEntity()).toList();
    await _localDataSource.upsertRemoteContacts(entities);
    return page.toRemotePageResult();
  }

  @override
  Future<void> searchRemote(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    final page = await _remoteDataSource.searchUsers(trimmed);
    final entities = page.users.map((dto) => dto.toEntity()).toList();
    await _localDataSource.upsertRemoteContacts(entities);
  }

  @override
  Future<Contact> createContact(Contact contact) async {
    final saved = contact.copyWith(
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now().toUtc(),
    );
    await _localDataSource.upsertContact(saved);
    await _syncQueue?.enqueueCreate(saved);
    _triggerBackgroundSync();
    return saved;
  }

  @override
  Future<Contact> updateContact(Contact contact) async {
    final saved = contact.copyWith(
      syncStatus: SyncStatus.pending,
      updatedAt: DateTime.now().toUtc(),
    );
    await _localDataSource.upsertContact(saved);
    await _syncQueue?.enqueueUpdate(saved);
    _triggerBackgroundSync();
    return saved;
  }

  @override
  Future<void> deleteContact(String localId) async {
    final existing = await _localDataSource.getContactById(localId);
    if (existing == null) return;

    // Remote-backed contacts are soft-deleted so refreshes do not resurrect them.
    if (existing.remoteId != null) {
      await _localDataSource.softDeleteContact(localId);
      await _syncQueue?.enqueueDelete(localId, remoteId: existing.remoteId);
      _triggerBackgroundSync();
    } else {
      // Offline-created contact not yet synced: delete locally and cancel queued create.
      await _localDataSource.deleteContact(localId);
      await _syncQueue?.enqueueDelete(localId, remoteId: null);
    }
  }

  int? _parseRemoteId(String localId) {
    if (!localId.startsWith('remote_')) return null;
    return int.tryParse(localId.substring('remote_'.length));
  }
}

/// Riverpod provider for [ContactsRepository].
final contactsRepositoryProvider = Provider<ContactsRepository>((ref) {
  final remoteDataSource = ref.watch(contactsRemoteDataSourceProvider);
  final localDataSource = ref.watch(contactsLocalDataSourceProvider);
  final syncQueueDataSource = ref.watch(syncQueueLocalDataSourceProvider);
  final syncRepository = ref.watch(syncRepositoryProvider);

  return ContactsRepositoryImpl(
    remoteDataSource: remoteDataSource,
    localDataSource: localDataSource,
    syncQueueDataSource: syncQueueDataSource,
    onTriggerSync: syncRepository.processQueue,
  );
});
