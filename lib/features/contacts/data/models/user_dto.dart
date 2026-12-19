import '../../../../core/errors/exceptions.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_status.dart';

/// Immutable Data Transfer Object representing a user from DummyJSON `/users`.
class UserDto {
  const UserDto({
    required this.id,
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.image = '',
    this.address = '',
    this.city = '',
    this.companyName = '',
    this.companyTitle = '',
  });

  final int id;
  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String image;
  final String address;
  final String city;
  final String companyName;
  final String companyTitle;

  factory UserDto.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final int? parsedId = switch (rawId) {
      int value => value,
      num value => value.toInt(),
      String value => int.tryParse(value),
      _ => null,
    };

    if (parsedId == null) {
      throw const ServerException('Malformed user payload: missing valid id.');
    }

    final rawAddress = json['address'];
    final addressMap = rawAddress is Map<String, dynamic> ? rawAddress : null;

    final rawCompany = json['company'];
    final companyMap = rawCompany is Map<String, dynamic> ? rawCompany : null;

    return UserDto(
      id: parsedId,
      firstName: _asString(json['firstName']),
      lastName: _asString(json['lastName']),
      email: _asString(json['email']),
      phone: _asString(json['phone']),
      image: _asString(json['image']),
      address: _asString(addressMap?['address']),
      city: _asString(addressMap?['city']),
      companyName: _asString(companyMap?['name']),
      companyTitle: _asString(companyMap?['title']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'firstName': firstName,
      'lastName': lastName,
      'email': email,
      'phone': phone,
      'image': image,
      'address': {'address': address, 'city': city},
      'company': {'name': companyName, 'title': companyTitle},
    };
  }

  /// Converts this remote DTO into a domain [Contact] entity.
  Contact toEntity({DateTime? updatedAt}) {
    return Contact(
      localId: 'remote_$id',
      remoteId: id,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      imageUrl: image,
      address: address,
      city: city,
      companyName: companyName,
      companyTitle: companyTitle,
      syncStatus: SyncStatus.synced,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  static String _asString(Object? value) {
    if (value == null) return '';
    return value.toString().trim();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserDto &&
        other.id == id &&
        other.firstName == firstName &&
        other.lastName == lastName &&
        other.email == email &&
        other.phone == phone &&
        other.image == image &&
        other.address == address &&
        other.city == city &&
        other.companyName == companyName &&
        other.companyTitle == companyTitle;
  }

  @override
  int get hashCode => Object.hash(
    id,
    firstName,
    lastName,
    email,
    phone,
    image,
    address,
    city,
    companyName,
    companyTitle,
  );
}
