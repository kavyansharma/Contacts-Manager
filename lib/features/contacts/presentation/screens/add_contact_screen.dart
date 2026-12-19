import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/contacts_providers.dart';
import '../widgets/contact_form.dart';

/// Screen for creating a new contact locally with immediate SQLite persistence.
class AddContactScreen extends ConsumerWidget {
  const AddContactScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSubmitting = ref.watch(
      contactsProvider.select((state) => state.isSubmitting),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Add Contact')),
      body: ContactForm(
        submitLabel: 'Save Contact',
        isSubmitting: isSubmitting,
        onSubmit: (data) async {
          final created = await ref
              .read(contactsProvider.notifier)
              .createContact(
                firstName: data.firstName,
                lastName: data.lastName,
                email: data.email,
                phone: data.phone,
                companyName: data.companyName,
                companyTitle: data.companyTitle,
                address: data.address,
                city: data.city,
              );

          if (!context.mounted) return;
          if (created != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('${created.fullName} saved')),
            );
            context.pop();
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not save contact.')),
            );
          }
        },
      ),
    );
  }
}
