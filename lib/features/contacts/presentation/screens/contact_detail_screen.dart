import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../shared/widgets/contact_avatar.dart';
import '../../../../shared/widgets/sync_status_badge.dart';
import '../../domain/entities/contact.dart';
import '../providers/contacts_providers.dart';

/// Displays full details of a contact observed reactively from SQLite,
/// with Edit and Delete (confirmation-gated) actions.
class ContactDetailScreen extends ConsumerWidget {
  const ContactDetailScreen({super.key, required this.localId});

  final String localId;

  Future<void> _confirmAndDelete(
    BuildContext context,
    WidgetRef ref,
    Contact contact,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Contact'),
          content: Text(
            'Are you sure you want to delete ${contact.fullName}? '
            'This change will be queued for synchronization.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_delete_button'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    final deleted = await ref
        .read(contactsProvider.notifier)
        .deleteContact(contact.localId);

    if (!context.mounted) return;
    if (deleted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${contact.fullName} deleted')));
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to delete contact.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(contactDetailProvider(localId));

    return detailAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Contact Details')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Contact Details')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Unable to load contact details.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ),
      data: (contact) {
        if (contact == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Contact Details')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.person_off_outlined, size: 56),
                    const SizedBox(height: 12),
                    const Text('Contact not found.'),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => context.pop(),
                      child: const Text('Back to Contacts'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final theme = Theme.of(context);
        final hasWork =
            contact.companyName.trim().isNotEmpty ||
            contact.companyTitle.trim().isNotEmpty;
        final hasAddress = contact.formattedAddress.isNotEmpty;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Contact Details'),
            actions: [
              IconButton(
                key: const Key('edit_contact_appbar_button'),
                tooltip: 'Edit contact',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => context.pushNamed(
                  AppRoutes.editContactName,
                  pathParameters: {'id': contact.localId},
                ),
              ),
              IconButton(
                key: const Key('delete_contact_appbar_button'),
                tooltip: 'Delete contact',
                icon: Icon(
                  Icons.delete_outline,
                  color: theme.colorScheme.error,
                ),
                onPressed: () => _confirmAndDelete(context, ref, contact),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: Column(
                    children: [
                      ContactAvatar(contact: contact, radius: 48),
                      const SizedBox(height: 16),
                      Text(
                        contact.fullName,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (contact.companyTitle.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          contact.companyTitle.trim(),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      SyncStatusBadge(status: contact.syncStatus),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _DetailSectionCard(
                title: 'Contact Information',
                children: [
                  _DetailRow(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    value: contact.email.trim().isNotEmpty
                        ? contact.email.trim()
                        : 'Not provided',
                  ),
                  const Divider(height: 20),
                  _DetailRow(
                    icon: Icons.phone_outlined,
                    label: 'Phone',
                    value: contact.phone.trim().isNotEmpty
                        ? contact.phone.trim()
                        : 'Not provided',
                  ),
                ],
              ),
              if (hasWork) ...[
                const SizedBox(height: 16),
                _DetailSectionCard(
                  title: 'Company',
                  children: [
                    if (contact.companyName.trim().isNotEmpty)
                      _DetailRow(
                        icon: Icons.business_outlined,
                        label: 'Organization',
                        value: contact.companyName.trim(),
                      ),
                    if (contact.companyName.trim().isNotEmpty &&
                        contact.companyTitle.trim().isNotEmpty)
                      const Divider(height: 20),
                    if (contact.companyTitle.trim().isNotEmpty)
                      _DetailRow(
                        icon: Icons.work_outline,
                        label: 'Role',
                        value: contact.companyTitle.trim(),
                      ),
                  ],
                ),
              ],
              if (hasAddress) ...[
                const SizedBox(height: 16),
                _DetailSectionCard(
                  title: 'Address',
                  children: [
                    _DetailRow(
                      icon: Icons.location_on_outlined,
                      label: 'Location',
                      value: contact.formattedAddress,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('edit_contact_button'),
                      onPressed: () => context.pushNamed(
                        AppRoutes.editContactName,
                        pathParameters: {'id': contact.localId},
                      ),
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('delete_contact_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(color: theme.colorScheme.error),
                      ),
                      onPressed: () => _confirmAndDelete(context, ref, contact),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DetailSectionCard extends StatelessWidget {
  const _DetailSectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }
}
