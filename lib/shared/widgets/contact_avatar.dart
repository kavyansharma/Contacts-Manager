import 'package:flutter/material.dart';

import '../../features/contacts/domain/entities/contact.dart';

/// Displays a circular contact avatar with graceful initials fallback when the
/// image URL is empty, offline, or fails to load.
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({super.key, required this.contact, this.radius = 24});

  final Contact contact;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final diameter = radius * 2;
    final hasImage = contact.imageUrl.trim().isNotEmpty;

    Widget fallback() {
      return Container(
        width: diameter,
        height: diameter,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: Text(
          contact.initials,
          style: TextStyle(
            color: colorScheme.onPrimaryContainer,
            fontSize: radius * 0.72,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (!hasImage) {
      return Semantics(label: '${contact.fullName} avatar', child: fallback());
    }

    return Semantics(
      label: '${contact.fullName} avatar',
      child: ClipOval(
        child: Image.network(
          contact.imageUrl,
          width: diameter,
          height: diameter,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => fallback(),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return fallback();
          },
        ),
      ),
    );
  }
}
