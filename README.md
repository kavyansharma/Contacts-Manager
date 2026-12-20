# Contacts Manager

An **offline-first** Flutter mobile application for managing contacts, built with Clean Architecture, Riverpod 3, GoRouter, Dio, and Drift (SQLite).

The local SQLite database is the **single source of truth**: all screens read reactively from SQLite, every create/update/delete persists locally without blocking on network availability, and a persistent synchronization queue automatically drains pending changes with exponential backoff when connectivity returns.

---

## Features

- **API Pagination & Infinite Scrolling**: Fetches contacts from `https://dummyjson.com/users` using `limit=20` and `skip` pagination, with automatic infinite scrolling (`ScrollController`) and pull-to-refresh (`RefreshIndicator`).
- **Debounced Name & Email Search**: Searches contacts by first name, last name, full name, and email with a `350 ms` debounce, stale-response cancellation tokens, immediate local SQLite filtering, and zero remote API calls while offline.
- **Full Contact CRUD**:
  - **View Details**: Large avatar with graceful initials fallback, full name, email, phone, company/role, address/city, and sync status badge.
  - **Create & Edit**: Reusable validated form (`First Name` required, email format validation, phone number validation, duplicate-submission prevention).
  - **Delete**: Confirmation dialog with immediate removal from UI views.
- **SQLite Local Persistence**: Powered by Drift (`contacts_manager_db`) with automatic database creation on first launch and schema migrations.
- **Offline-First Functionality**: Seamless reading, searching, creating, editing, and deleting without internet access, including graceful handling of an empty database on first offline launch.
- **Persistent Synchronization Queue**: Stores pending `create`, `update`, and `delete` operations in SQLite (`sync_queue`), surviving app restarts and recovering interrupted `processing` operations automatically.
- **Automatic Synchronization**: Monitors network connectivity via `connectivity_plus` and automatically drains eligible queued operations when connectivity returns.
- **Retry & Exponential Backoff**: Retries transient failures with persisted retry counts and exponential delays (`2 s`, `4 s`, `8 s`, `16 s`, `32 s`, capped at `5 min`, max `5` retries) while marking permanent `4xx`/validation errors as failed immediately.
- **Live Sync & Connectivity Indicators**: Per-contact `Synced`, `Pending`, and `Failed` badges, AppBar Online/Offline indicator, non-blocking `OfflineBanner`, and `SyncStatusBanner` with manual **Sync Now** / **Retry** actions.
- **Responsive Material 3 UI**: Clean white-and-blue theme with light and dark mode support, overflow-safe typography, tooltips, and support for small screens and system text scaling.

---

## Technology Stack & Exact Versions

### SDK Versions
- **Flutter:** `3.44.5` (channel `stable`)
- **Dart:** `3.12.2` (stable, null safety)

### Core Dependencies (`pubspec.yaml`)
| Package | Version | Purpose |
| :--- | :--- | :--- |
| `flutter_riverpod` | `^3.5.0` | Riverpod 3 state management & dependency injection |
| `go_router` | `^18.2.1` | Declarative navigation with stable route parameters |
| `dio` | `^5.11.1` | HTTP client with timeouts and typed error mapping |
| `drift` | `^2.36.0` | Type-safe SQLite ORM & reactive streams |
| `drift_flutter` | `^0.3.1` | Cross-platform SQLite connection initialization |
| `connectivity_plus` | `^7.3.2` | Network connectivity monitoring |

### Dev Dependencies (`pubspec.yaml`)
| Package | Version | Purpose |
| :--- | :--- | :--- |
| `drift_dev` | `^2.36.0` | Drift SQLite code generation |
| `build_runner` | `^2.15.1` | Build tool for generated `.g.dart` files |
| `mocktail` | `^1.0.5` | Null-safe mocking for unit and widget tests |
| `flutter_lints` | `^6.0.0` | Recommended Dart & Flutter lints |

---

## Clean Architecture Folder Structure

```text
lib/
  core/
    constants/
      app_constants.dart            # API URLs, timeouts, debounce, backoff, route constants
    errors/
      exceptions.dart               # Data-layer AppException hierarchy
      failures.dart                 # Domain-level sealed Failure hierarchy & mapper
    network/
      connectivity_providers.dart   # Riverpod connectivity stream & isOnlineProvider
      connectivity_service.dart     # ConnectivityService abstraction + connectivity_plus impl
      dio_client.dart               # Configured Dio client & DioException mapper
    router/
      app_router.dart               # Centralized GoRouter configuration (Riverpod provider)
    theme/
      app_theme.dart                # Material 3 white-and-blue light & dark themes
    utils/
      validators.dart               # Reusable name, email, and phone validators
  features/
    contacts/
      data/
        datasources/
          local/
            contacts_database.dart        # Drift SQLite schema (contacts + sync_queue, v2)
            contacts_database.g.dart      # Generated Drift code
            contacts_local_datasource.dart # SQLite CRUD, pagination, local search, streams
          remote/
            contacts_remote_datasource.dart # DummyJSON /users, /users/search, CRUD endpoints
        models/
          user_dto.dart             # Immutable UserDto with safe JSON parsing
          users_page_dto.dart       # Immutable paginated UsersPageDto
        repositories/
          contacts_repository_impl.dart # Offline-first repository combining SQLite, API & queue
      domain/
        entities/
          contact.dart              # Pure immutable Contact domain entity
          sync_status.dart          # SyncStatus enum (synced, pending, failed)
        repositories/
          contacts_repository.dart  # Domain ContactsRepository interface & RemotePageResult
        usecases/
          create_contact_usecase.dart     # CreateContactUseCase
          delete_contact_usecase.dart     # DeleteContactUseCase
          get_contact_by_id_usecase.dart  # GetContactByIdUseCase & WatchContactByIdUseCase
          get_contacts_usecase.dart       # WatchContactsUseCase & FetchContactsPageUseCase
          search_contacts_usecase.dart    # SearchContactsUseCase
          update_contact_usecase.dart     # UpdateContactUseCase
      presentation/
        providers/
          contacts_notifier.dart          # Riverpod 3 Notifier (pagination, debounce, CRUD, errors)
          contacts_providers.dart         # Granular selectors & contactDetailProvider
          contacts_state.dart             # Immutable ContactsState & PaginationState
          contacts_usecase_providers.dart # Riverpod providers for contacts domain use cases
        screens/
          add_contact_screen.dart
          contact_detail_screen.dart
          contacts_home_screen.dart
          edit_contact_screen.dart
        widgets/
          contact_form.dart         # Reusable validated contact form
          contact_list_tile.dart    # Contact card widget
          contact_search_bar.dart   # Debounced search bar widget
    sync/
      data/
        backoff_policy.dart               # Exponential backoff & error classification
        sync_queue_local_datasource.dart  # Persistent SQLite queue with coalescing
        sync_worker.dart                  # Single-flight background sync worker
      domain/
        sync_contacts_usecase.dart  # SyncContactsUseCase (processQueue & retryFailed)
        sync_operation.dart         # SyncOperation & SyncSummary entities
        sync_repository.dart        # Domain SyncRepository interface
      presentation/
        sync_providers.dart         # Riverpod providers for queue, worker, use case & summary
        sync_status_banner.dart     # Non-blocking sync status & retry banner
  shared/
    widgets/
      connectivity_banner.dart      # ConnectivityStatusChip & OfflineBanner
      contact_avatar.dart           # Circular avatar with initials fallback
      sync_status_badge.dart        # Synced / Pending / Failed status pill
  main.dart                         # Minimal app entry point with ProviderScope
test/
  features/
    contacts/
      domain/
        usecases/
          contacts_usecases_test.dart # Unit tests for contacts & sync domain use cases
```

---

## Architecture Explanation & Data Flow

The project follows strict layered Clean Architecture with dependency injection managed exclusively through Riverpod 3:

1. **Presentation Layer** (`screens/`, `widgets/`, `providers/`):
   - Widgets contain zero networking or SQLite logic.
   - `ContactsNotifier`, `contactDetailProvider`, and `SyncStatusBanner` invoke pure-Dart domain use cases injected through Riverpod providers (`contacts_usecase_providers.dart` and `sync_providers.dart`).
   - `ContactsHomeScreen` and `ContactDetailScreen` observe `contactsProvider` and `contactDetailProvider(localId)`, which stream live updates directly from Drift SQLite.
2. **Domain Layer** (`entities/`, `repositories/`, `usecases/`):
   - Pure Dart entities (`Contact`, `SyncStatus`, `SyncOperation`, `SyncSummary`), repository contracts (`ContactsRepository`, `SyncRepository`), and use cases (`WatchContactsUseCase`, `FetchContactsPageUseCase`, `SearchContactsUseCase`, `GetContactByIdUseCase`, `WatchContactByIdUseCase`, `CreateContactUseCase`, `UpdateContactUseCase`, `DeleteContactUseCase`, `SyncContactsUseCase`) with no Flutter, Dio, or Drift dependencies.
3. **Data Layer** (`datasources/`, `models/`, `repositories/`, `sync/data/`):
   - **Reads**: `watchContacts(query:)` and `watchContactById(localId)` return reactive Drift SQLite streams.
   - **Remote Sync-In**: `fetchRemotePage(limit:, skip:)` and `searchRemote(query)` fetch from DummyJSON and merge into SQLite inside a transaction (`upsertRemoteContacts`) without overwriting unsynced local changes or resurrecting soft-deleted contacts.
   - **Local Writes**: `createContact`, `updateContact`, and `deleteContact` immediately persist to SQLite, enqueue a coalesced operation in `sync_queue`, and trigger `SyncWorker.processQueue()` asynchronously without blocking the UI.

---

## Database Schema

Drift SQLite database (`contacts_manager_db`, `schemaVersion = 2`) with `MigrationStrategy` upgrading v1 → v2 safely.

### 1. `contacts` Table
| Column | Type | Notes |
| :--- | :--- | :--- |
| `local_id` | `TEXT` (Primary Key) | Stable local identifier (`remote_<id>` or `local_<timestamp>_<n>`) |
| `remote_id` | `INTEGER` (nullable) | DummyJSON numeric user ID (`null` until synced) |
| `first_name` | `TEXT` | Required contact first name |
| `last_name` | `TEXT` (default `''`) | Contact last name |
| `email` | `TEXT` (default `''`) | Email address |
| `phone` | `TEXT` (default `''`) | Phone number |
| `image_url` | `TEXT` (default `''`) | Avatar URL |
| `address` / `city` | `TEXT` (default `''`) | Street address and city |
| `company_name` / `company_title` | `TEXT` (default `''`) | Company and job title |
| `sync_status` | `TEXT` (default `'synced'`) | `synced`, `pending`, or `failed` |
| `is_deleted` | `BOOLEAN` (default `false`) | Soft-delete flag hiding deleted remote contacts immediately |
| `created_at` / `updated_at` | `DATETIME` | Creation and modification timestamps |

### 2. `sync_queue` Table
| Column | Type | Notes |
| :--- | :--- | :--- |
| `id` | `INTEGER` (PK, auto-increment) | Strictly increasing ID preserving chronological FIFO order |
| `contact_local_id` | `TEXT` | Target contact's `local_id` |
| `operation_type` | `TEXT` | `create`, `update`, or `delete` |
| `payload_json` | `TEXT` (default `'{}'`) | Serialized JSON contact payload (or `{"remoteId": ...}` for delete) |
| `status` | `TEXT` (default `'pending'`) | `pending`, `processing`, or `failed` |
| `retry_count` | `INTEGER` (default `0`) | Failed attempt count |
| `next_retry_at` | `DATETIME` (nullable) | Earliest UTC timestamp eligible for retry |
| `last_error` | `TEXT` (nullable) | Error message from the most recent failure |
| `created_at` / `updated_at` | `DATETIME` | Audit and ordering timestamps |

---

## Offline Synchronization Workflow

1. **Immediate Local Persistence**: User creates, edits, or deletes a contact → SQLite `contacts` updates immediately (`sync_status = pending`), UI refreshes via Drift stream, and an entry is enqueued in `sync_queue`.
2. **Connectivity-Driven Auto-Sync**: `SyncWorker` listens to `ConnectivityService.onConnectivityChanged` and automatically calls `processQueue()` whenever connectivity transitions to online (as well as once on app startup).
3. **Crash / Restart Recovery**: On first run after app launch, `recoverStuckProcessingOperations()` resets any rows left in `processing` back to `pending` so interrupted operations are never lost.
4. **Single-Flight Execution**: An in-memory lock (`_isProcessing`) paired with an atomic SQLite claim (`WHERE id = ? AND status = 'pending'`) prevents duplicate workers or double-execution.
5. **Retry & Exponential Backoff (`ExponentialBackoffPolicy`)**:
   - **Transient errors** (`NetworkException`, `RequestTimeoutException`, HTTP `408`, `429`, `5xx`): retried with exponential backoff (`2 s → 4 s → 8 s → 16 s → 32 s`, capped at `5 min`, up to `maxRetries = 5`). Both `retry_count` and `next_retry_at` are persisted in SQLite. Once retries are exhausted, the operation and contact are marked `failed`.
   - **Permanent errors** (`ValidationException`, `FormatException`, non-408/429 HTTP `4xx`): marked `failed` immediately without retrying automatically.
   - **Manual Retry**: Users can tap **Retry** in `SyncStatusBanner` to invoke `retryFailedOperations()`, resetting failed/delayed operations back to `pending` and triggering an immediate sync pass.

---

## Conflict-Resolution & Ordering Policy

To avoid duplicate requests and unsafe operation ordering for the same contact, `SyncQueueLocalDataSource` coalesces operations transactionally at enqueue time:

- **Multiple offline edits (`update` + `update`)**: Coalesced in place into a single `update` carrying the latest payload.
- **Create then edit before sync (`create` + `update`)**: Merged into the existing `create` operation with the latest payload.
- **Create then delete before sync (`create` + `delete`)**: Cancels all queued operations for that contact and hard-deletes the local row (zero remote calls).
- **Edit then delete before sync (`update` + `delete`)**: Removes superseded `update` operations and queues a single `delete` operation.
- **Strict per-contact FIFO ordering**: Operations execute in chronological order (`created_at ASC, id ASC`). If an operation fails for a contact, subsequent operations for that same contact are skipped in that pass while independent contacts continue processing.
- **Local-wins merge on remote refresh**: `upsertRemoteContacts` never overwrites local rows where `sync_status != synced` or `is_deleted == true`.

---

## Error Handling

- **Data Layer (`AppException`)**: `mapDioException()` translates timeouts (`RequestTimeoutException`), connectivity drops (`NetworkException`), HTTP `404` (`NotFoundException`), server errors (`ServerException`), and malformed JSON payloads cleanly; Drift errors are wrapped in `CacheException`.
- **Domain Layer (`Failure`)**: Sealed hierarchy (`NetworkFailure`, `ServerFailure`, `CacheFailure`, `ValidationFailure`, `UnexpectedFailure`) produced via `failureFromException()`.
- **Presentation Layer**:
  - When cached contacts exist, network/server failures display a **non-blocking inline error banner** with Retry and Dismiss actions—never wiping or hiding cached contacts.
  - Only when the local cache is completely empty does the screen show a full-screen error state with a Retry button.

---

## Installation & Setup Instructions

### Prerequisites
- Flutter `3.44.5` (stable) / Dart `3.12.2`
- Android SDK / Android Studio (for Android builds or emulator runs)

### 1. Install Dependencies
```bash
flutter pub get
```

### 2. Generate Drift Database Code
```bash
dart run build_runner build --delete-conflicting-outputs
```

### 3. Run the Application
Connect an Android device or start an Android emulator (`flutter emulators --launch <emulator_id>`), then run:
```bash
flutter run
```

### 4. Run Formatting, Static Analysis & Tests
```bash
dart format .
flutter analyze
flutter test
flutter test --coverage
```

---

## Test Suite & Actual Coverage Results

All **84 unit and widget tests** currently pass and run completely offline with mocked network dependencies (`Mocktail`) and in-memory/file-backed Drift SQLite databases:

- **Unit Tests**:
  - Domain use cases for contacts CRUD, pagination, search, detail lookup, and sync orchestration (`test/features/contacts/domain/usecases/contacts_usecases_test.dart`)
  - DTO parsing, null/missing field handling, malformed JSON (`user_dto_test.dart`)
  - Dio remote data source pagination, search, CRUD & error mapping (`contacts_remote_datasource_test.dart`)
  - Drift SQLite CRUD, pagination, local search, Unicode/long names/duplicate emails, merge preservation & close/reopen persistence (`contacts_local_datasource_test.dart`)
  - Offline-first repository behavior, offline fallback & refresh preservation (`contacts_repository_impl_test.dart`)
  - Riverpod 3 `ContactsNotifier` pagination, duplicate-request guards, 350 ms search debounce, stale-response rejection & offline search (`contacts_notifier_test.dart`)
  - Exponential backoff, persistent sync queue coalescing/recovery, and `SyncWorker` auto-sync, retry exhaustion, permanent failures & single-flight execution (`backoff_policy_test.dart`, `sync_queue_local_datasource_test.dart`, `sync_worker_test.dart`)
- **Widget Tests**:
  - Home screen, contact list, empty state, debounced search, Add/Edit form validation & duplicate-save prevention, Contact Details navigation, Delete confirmation dialog, `SyncStatusBanner`, `OfflineBanner`, inline vs full-screen errors, and small-screen (`320×568`) + `1.6×` text-scaling overflow checks (`widget_test.dart`, `contacts_screens_test.dart`, `contacts_edge_cases_test.dart`).

### Measured Line Coverage (Phase 8 Baseline, `flutter test --coverage`)
| Scope | Lines Hit / Total | Coverage |
| :--- | :--- | :--- |
| **Non-generated `lib/` code** | `1,516 / 1,808` | **83.8%** |
| **Data + Domain layers (non-generated)** | `668 / 808` | **82.7%** |
| **All `lib/` files (including `contacts_database.g.dart`)** | `1,820 / 2,777` | **65.5%** |

*(Remaining uncovered lines are primarily generated Drift boilerplate in `contacts_database.g.dart`, platform-bound `ConnectivityPlusService` calls, and `driftDatabase()` platform file-open hooks.)*

---

## Known Limitations & Assumptions

1. **DummyJSON Simulated Mutations**: `https://dummyjson.com` simulates `POST /users/add`, `PUT /users/{id}`, and `DELETE /users/{id}` without persisting changes server-side. All actual mutations are maintained authoritatively in local SQLite, and deleted remote-backed contacts remain soft-deleted (`is_deleted = true`) so subsequent `/users` refreshes never resurrect them.
2. **Partial Live Android Emulator Verification (`Medium_Phone_D`, Android 17 / API 37)**:
   - Live verification on `Medium_Phone_D` (`Android 17 / API 37`) passed for the Home screen & contact list, Contact Details, debounced Search, Add Contact, Edit Contact, Delete Contact (confirmation + removal), and Offline mode with local SQLite persistence.
   - No Flutter exceptions or layout (`RenderFlex`) overflows were detected in `adb logcat`.
   - The live *offline-create → reconnect auto-sync* flow could not be fully verified on the emulator because the emulator encountered an Android ANR under CPU software rendering (`-gpu swiftshader_indirect`). The automated sync test suite (`sync_worker_test.dart`) covers and passes this workflow.
3. **Connectivity Signal vs Reachability**: `connectivity_plus` reports network transport availability rather than guaranteed server reachability; actual request failures are handled by `SyncWorker` retry/backoff and repository error mapping.

---

## Completed & Incomplete Assignment Requirements

### Completed
- [x] Flutter stable + Dart null safety, Riverpod 3, GoRouter, Dio, Drift SQLite, Connectivity Plus, Mocktail, Build Runner
- [x] Clean layered architecture (Presentation / Domain / Data) with Riverpod DI
- [x] Contacts list with DummyJSON pagination (`limit`/`skip`), infinite scrolling, pull-to-refresh, loading/empty/error states & retry
- [x] Search by name & email with 350 ms debounce, local SQLite offline search, and stale-response protection
- [x] Contact Details screen with full fields, Edit, and confirmation-gated Delete
- [x] Reusable validated Add/Edit Contact form with duplicate-submission protection
- [x] Offline-first SQLite single source of truth + persistent `sync_queue`
- [x] Automatic sync on connectivity restoration, exponential backoff, retry limits, permanent failure handling, crash recovery, and operation coalescing
- [x] Connectivity and per-contact / global sync status indicators
- [x] Material 3 white-and-blue light & dark themes, responsive layouts
- [x] 84 passing unit & widget tests (including domain use-case tests; Phase 8 baseline coverage: `83.8%` non-generated, `82.7%` data/domain)
- [x] `dart format .`, `flutter analyze`, and `flutter test` passing cleanly
- [x] Comprehensive `README.md`
- [x] Live Android emulator verification (`Medium_Phone_D`, Android 17 / API 37) for Home, Details, Search, Add, Edit, Delete, Offline local database access, and zero Flutter exceptions/overflows

### Incomplete / Pending Manual Verification
- [ ] Live manual verification of offline-create → reconnect auto-sync on a hardware-accelerated Android emulator or physical Android device (blocked on `Medium_Phone_D` by a software-rendering ANR; automated sync tests pass)
