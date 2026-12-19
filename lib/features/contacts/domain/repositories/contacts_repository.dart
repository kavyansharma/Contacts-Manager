import '../entities/contact.dart';

/// Pagination metadata returned when fetching a remote page of contacts.
class RemotePageResult {
  const RemotePageResult({
    required this.fetchedCount,
    required this.total,
    required this.skip,
    required this.limit,
  });

  final int fetchedCount;
  final int total;
  final int skip;
  final int limit;

  bool get hasMore => (skip + fetchedCount) < total;
}

/// Domain repository contract for managing contacts with an offline-first strategy.
///
/// The local SQLite database is the single source of truth.
abstract interface class ContactsRepository {
  /// Watches active (non-deleted) contacts from local storage, optionally filtered by [query].
  Stream<List<Contact>> watchContacts({String query = ''});

  /// Watches a single contact by its [localId] from local storage.
  Stream<Contact?> watchContactById(String localId);

  /// Reads a single contact by its [localId] from local storage.
  Future<Contact?> getContactById(String localId);

  /// Fetches a page from the remote API and merges it into the local database
  /// without overwriting unsynced local changes.
  Future<RemotePageResult> fetchRemotePage({
    required int limit,
    required int skip,
  });

  /// Searches remote contacts and merges matches into the local database.
  Future<void> searchRemote(String query);

  /// Creates a contact immediately in local storage and enqueues a sync operation.
  Future<Contact> createContact(Contact contact);

  /// Updates a contact immediately in local storage and enqueues/coalesces a sync operation.
  Future<Contact> updateContact(Contact contact);

  /// Soft-deletes or removes a contact immediately from the UI and enqueues/cancels sync.
  Future<void> deleteContact(String localId);
}
