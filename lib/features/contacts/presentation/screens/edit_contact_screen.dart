import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/contacts_providers.dart';
import '../widgets/contact_form.dart';

/// Screen for editing an existing contact pre-filled from SQLite.
class EditContactScreen extends ConsumerWidget {
  const EditContactScreen({super.key, required this.localId});

  final String localId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(contactDetailProvider(localId));
    final isSubmitting = ref.watch(
      contactsProvider.select((state) => state.isSubmitting),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Contact')),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            const Center(child: Text('Unable to load contact for editing.')),
        data: (contact) {
          if (contact == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Contact not found.'),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => context.pop(),
                    child: const Text('Go Back'),
                  ),
                ],
              ),
            );
          }

          return ContactForm(
            initialContact: contact,
            submitLabel: 'Update Contact',
            isSubmitting: isSubmitting,
            onSubmit: (data) async {
              final updated = await ref
                  .read(contactsProvider.notifier)
                  .updateContact(
                    contact.copyWith(
                      firstName: data.firstName,
                      lastName: data.lastName,
                      email: data.email,
                      phone: data.phone,
                      companyName: data.companyName,
                      companyTitle: data.companyTitle,
                      address: data.address,
                      city: data.city,
                    ),
                  );

              if (!context.mounted) return;
              if (updated != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${updated.fullName} updated')),
                );
                context.pop();
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Could not update contact.')),
                );
              }
            },
          );
        },
      ),
    );
  }
}
