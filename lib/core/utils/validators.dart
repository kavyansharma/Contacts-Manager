/// Reusable form validation helpers for contact fields.
abstract final class ContactValidators {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );

  static final RegExp _phoneRegex = RegExp(r'^\+?[0-9\s\-().]{7,20}$');

  /// Validates that a contact name is non-empty.
  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Name is required.';
    }
    if (trimmed.length < 2) {
      return 'Name must be at least 2 characters.';
    }
    return null;
  }

  /// Validates email format when provided (or optionally required).
  static String? validateEmail(String? value, {bool required = false}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return required ? 'Email is required.' : null;
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  /// Validates phone number format when provided (or optionally required).
  static String? validatePhone(String? value, {bool required = false}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return required ? 'Phone number is required.' : null;
    }
    final digitsOnly = trimmed.replaceAll(RegExp(r'\D'), '');
    if (!_phoneRegex.hasMatch(trimmed) || digitsOnly.length < 7) {
      return 'Enter a valid phone number.';
    }
    return null;
  }
}
