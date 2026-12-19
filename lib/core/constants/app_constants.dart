/// Centralized application constants for Contacts Manager.
abstract final class AppConstants {
  static const String appName = 'Contacts Manager';

  // API
  static const String apiBaseUrl = 'https://dummyjson.com';
  static const String usersEndpoint = '/users';
  static const String usersSearchEndpoint = '/users/search';
  static const String usersAddEndpoint = '/users/add';
  static const int defaultPageSize = 20;
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);

  // Search
  static const Duration searchDebounceDuration = Duration(milliseconds: 350);

  // Pagination & UI
  static const double scrollLoadMoreThreshold = 200.0;

  // Local storage
  static const String databaseName = 'contacts_manager_db';

  // Synchronization & exponential backoff
  static const int maxSyncRetries = 5;
  static const Duration initialRetryDelay = Duration(seconds: 2);
  static const Duration maxRetryDelay = Duration(minutes: 5);
}

/// Centralized GoRouter route path and name constants.
abstract final class AppRoutes {
  static const String contactsPath = '/';
  static const String contactsName = 'contacts';

  static const String addContactPath = '/contacts/new';
  static const String addContactName = 'add-contact';

  static const String contactDetailsPath = '/contacts/:id';
  static const String contactDetailsName = 'contact-details';

  static const String editContactPath = '/contacts/:id/edit';
  static const String editContactName = 'edit-contact';
}
