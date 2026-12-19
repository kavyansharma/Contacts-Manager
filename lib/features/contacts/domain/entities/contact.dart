import 'sync_status.dart';

/// Pure domain entity representing a contact stored locally and synced remotely.
class Contact {
  const Contact({
    required this.localId,
    this.remoteId,
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.imageUrl = '',
    this.address = '',
    this.city = '',
    this.companyName = '',
    this.companyTitle = '',
    this.syncStatus = SyncStatus.synced,
    required this.updatedAt,
  });

  /// Stable local identifier (e.g. `remote_<id>` or UUID for offline-created contacts).
  final String localId;

  /// Remote DummyJSON user ID, or `null` if created offline and not yet synced.
  final int? remoteId;

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String imageUrl;
  final String address;
  final String city;
  final String companyName;
  final String companyTitle;
  final SyncStatus syncStatus;
  final DateTime updatedAt;

  String get fullName {
    final combined = '$firstName $lastName'.trim();
    return combined.isEmpty ? 'Unnamed Contact' : combined;
  }

  String get initials {
    final parts = fullName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get formattedAddress {
    final parts = [
      address.trim(),
      city.trim(),
    ].where((part) => part.isNotEmpty).toList();
    return parts.join(', ');
  }

  Contact copyWith({
    String? localId,
    int? remoteId,
    bool clearRemoteId = false,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? imageUrl,
    String? address,
    String? city,
    String? companyName,
    String? companyTitle,
    SyncStatus? syncStatus,
    DateTime? updatedAt,
  }) {
    return Contact(
      localId: localId ?? this.localId,
      remoteId: clearRemoteId ? null : (remoteId ?? this.remoteId),
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      imageUrl: imageUrl ?? this.imageUrl,
      address: address ?? this.address,
      city: city ?? this.city,
      companyName: companyName ?? this.companyName,
      companyTitle: companyTitle ?? this.companyTitle,
      syncStatus: syncStatus ?? this.syncStatus,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Contact &&
        other.localId == localId &&
        other.remoteId == remoteId &&
        other.firstName == firstName &&
        other.lastName == lastName &&
        other.email == email &&
        other.phone == phone &&
        other.imageUrl == imageUrl &&
        other.address == address &&
        other.city == city &&
        other.companyName == companyName &&
        other.companyTitle == companyTitle &&
        other.syncStatus == syncStatus &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    localId,
    remoteId,
    firstName,
    lastName,
    email,
    phone,
    imageUrl,
    address,
    city,
    companyName,
    companyTitle,
    syncStatus,
    updatedAt,
  );
}
