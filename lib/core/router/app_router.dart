import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/contacts/presentation/screens/add_contact_screen.dart';
import '../../features/contacts/presentation/screens/contact_detail_screen.dart';
import '../../features/contacts/presentation/screens/contacts_home_screen.dart';
import '../../features/contacts/presentation/screens/edit_contact_screen.dart';
import '../constants/app_constants.dart';

/// Centralized GoRouter configuration provided via Riverpod 3.
final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.contactsPath,
    routes: [
      GoRoute(
        path: AppRoutes.contactsPath,
        name: AppRoutes.contactsName,
        builder: (context, state) => const ContactsHomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.addContactPath,
        name: AppRoutes.addContactName,
        builder: (context, state) => const AddContactScreen(),
      ),
      GoRoute(
        path: AppRoutes.contactDetailsPath,
        name: AppRoutes.contactDetailsName,
        builder: (context, state) {
          final localId = state.pathParameters['id']!;
          return ContactDetailScreen(localId: localId);
        },
      ),
      GoRoute(
        path: AppRoutes.editContactPath,
        name: AppRoutes.editContactName,
        builder: (context, state) {
          final localId = state.pathParameters['id']!;
          return EditContactScreen(localId: localId);
        },
      ),
    ],
  );
});
