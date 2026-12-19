import '../../../../core/errors/exceptions.dart';
import '../../domain/repositories/contacts_repository.dart';
import 'user_dto.dart';

/// Immutable paginated response DTO for DummyJSON `/users` and `/users/search`.
class UsersPageDto {
  const UsersPageDto({
    required this.users,
    required this.total,
    required this.skip,
    required this.limit,
  });

  final List<UserDto> users;
  final int total;
  final int skip;
  final int limit;

  factory UsersPageDto.fromJson(Map<String, dynamic> json) {
    final rawUsers = json['users'];
    if (rawUsers is! List) {
      throw const ServerException(
        'Malformed users page payload: expected "users" list.',
      );
    }

    final parsedUsers = <UserDto>[];
    for (final item in rawUsers) {
      if (item is! Map<String, dynamic>) {
        throw const ServerException(
          'Malformed users page payload: user entry is not a JSON object.',
        );
      }
      parsedUsers.add(UserDto.fromJson(item));
    }

    return UsersPageDto(
      users: List.unmodifiable(parsedUsers),
      total: _asInt(json['total'], fallback: parsedUsers.length),
      skip: _asInt(json['skip'], fallback: 0),
      limit: _asInt(json['limit'], fallback: parsedUsers.length),
    );
  }

  RemotePageResult toRemotePageResult() {
    return RemotePageResult(
      fetchedCount: users.length,
      total: total,
      skip: skip,
      limit: limit,
    );
  }

  static int _asInt(Object? value, {required int fallback}) {
    return switch (value) {
      int v => v,
      num v => v.toInt(),
      String v => int.tryParse(v) ?? fallback,
      _ => fallback,
    };
  }
}
