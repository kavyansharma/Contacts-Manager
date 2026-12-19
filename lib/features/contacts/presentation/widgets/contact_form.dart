import 'package:flutter/material.dart';

import '../../../../core/utils/validators.dart';
import '../../domain/entities/contact.dart';

/// Structured form data produced by [ContactForm].
class ContactFormData {
  const ContactFormData({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.companyName,
    required this.companyTitle,
    required this.address,
    required this.city,
  });

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String companyName;
  final String companyTitle;
  final String address;
  final String city;
}

/// Reusable contact form shared by Add Contact and Edit Contact screens.
class ContactForm extends StatefulWidget {
  const ContactForm({
    super.key,
    this.initialContact,
    required this.submitLabel,
    required this.isSubmitting,
    required this.onSubmit,
  });

  final Contact? initialContact;
  final String submitLabel;
  final bool isSubmitting;
  final Future<void> Function(ContactFormData data) onSubmit;

  @override
  State<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<ContactForm> {
  final _formKey = GlobalKey<FormState>();
  bool _hasAttemptedSubmit = false;

  late final TextEditingController _firstNameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final TextEditingController _companyNameController;
  late final TextEditingController _companyTitleController;
  late final TextEditingController _addressController;
  late final TextEditingController _cityController;

  @override
  void initState() {
    super.initState();
    final contact = widget.initialContact;
    _firstNameController = TextEditingController(
      text: contact?.firstName ?? '',
    );
    _lastNameController = TextEditingController(text: contact?.lastName ?? '');
    _emailController = TextEditingController(text: contact?.email ?? '');
    _phoneController = TextEditingController(text: contact?.phone ?? '');
    _companyNameController = TextEditingController(
      text: contact?.companyName ?? '',
    );
    _companyTitleController = TextEditingController(
      text: contact?.companyTitle ?? '',
    );
    _addressController = TextEditingController(text: contact?.address ?? '');
    _cityController = TextEditingController(text: contact?.city ?? '');
  }

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _companyNameController.dispose();
    _companyTitleController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (widget.isSubmitting) return;

    setState(() => _hasAttemptedSubmit = true);
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    await widget.onSubmit(
      ContactFormData(
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        companyName: _companyNameController.text.trim(),
        companyTitle: _companyTitleController.text.trim(),
        address: _addressController.text.trim(),
        city: _cityController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Form(
      key: _formKey,
      autovalidateMode: _hasAttemptedSubmit
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Basic Information',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('contact_first_name_field'),
              controller: _firstNameController,
              enabled: !widget.isSubmitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'First Name *',
                prefixIcon: Icon(Icons.person_outline),
              ),
              validator: ContactValidators.validateName,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('contact_last_name_field'),
              controller: _lastNameController,
              enabled: !widget.isSubmitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Last Name',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('contact_email_field'),
              controller: _emailController,
              enabled: !widget.isSubmitting,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'name@example.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (value) => ContactValidators.validateEmail(value),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('contact_phone_field'),
              controller: _phoneController,
              enabled: !widget.isSubmitting,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                hintText: '+1 555-0100',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (value) => ContactValidators.validatePhone(value),
            ),
            const SizedBox(height: 24),
            Text(
              'Additional Details (Optional)',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('contact_company_field'),
              controller: _companyNameController,
              enabled: !widget.isSubmitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Company',
                prefixIcon: Icon(Icons.business_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('contact_title_field'),
              controller: _companyTitleController,
              enabled: !widget.isSubmitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Job Title',
                prefixIcon: Icon(Icons.work_outline),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('contact_address_field'),
              controller: _addressController,
              enabled: !widget.isSubmitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Street Address',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('contact_city_field'),
              controller: _cityController,
              enabled: !widget.isSubmitting,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleSubmit(),
              decoration: const InputDecoration(
                labelText: 'City',
                prefixIcon: Icon(Icons.location_city_outlined),
              ),
            ),
            const SizedBox(height: 28),
            FilledButton(
              key: const Key('contact_submit_button'),
              onPressed: widget.isSubmitting ? null : _handleSubmit,
              child: widget.isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.submitLabel),
            ),
          ],
        ),
      ),
    );
  }
}
