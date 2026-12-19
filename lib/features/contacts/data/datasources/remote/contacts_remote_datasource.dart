import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/constants/app_constants.dart';
import '../../../../../core/errors/exceptions.dart';
import '../../../../../core/network/dio_client.dart';
import '../../models/user_dto.dart';
import '../../models/users_page_dto.dart';

/// Contract for remote DummyJSON contacts API operations.
abstract interface class ContactsRemoteDataSource {
  /// Fetches a paginated list of users from `/users?limit=<limit>&skip=<skip>`.
  Future<UsersPageDto> fetchUsers({
    int limit = AppConstants.defaultPageSize,
    int skip = 0,
  });

  /// Searches remote users via `/users/search?q=<query>&limit=<limit>&skip=<skip>`.
  Future<UsersPageDto> searchUsers(
    String query, {
    int limit = AppConstants.defaultPageSize,
    int skip = 0,
  });

  /// Fetches a single user by numeric remote [id] from `/users/<id>`.
  Future<UserDto> fetchUserById(int id);

  /// Sends a simulated user creation request to `POST /users/add`.
  Future<UserDto> createUser(Map<String, dynamic> payload);

  /// Sends a simulated user update request to `PUT /users/<id>`.
  Future<UserDto> updateUser(int id, Map<String, dynamic> payload);

  /// Sends a simulated user deletion request to `DELETE /users/<id>`.
  Future<void> deleteUser(int id);
}

/// Dio-backed implementation of [ContactsRemoteDataSource].
final class ContactsRemoteDataSourceImpl implements ContactsRemoteDataSource {
  const ContactsRemoteDataSourceImpl(this._dio);

  final Dio _dio;

  @override
  Future<UsersPageDto> fetchUsers({
    int limit = AppConstants.defaultPageSize,
    int skip = 0,
  }) async {
    return _executeRequest(() async {
      final response = await _dio.get<Object?>(
        AppConstants.usersEndpoint,
        queryParameters: {'limit': limit, 'skip': skip},
      );
      final data = _requireJsonMap(response.data);
      return UsersPageDto.fromJson(data);
    });
  }

  @override
  Future<UsersPageDto> searchUsers(
    String query, {
    int limit = AppConstants.defaultPageSize,
    int skip = 0,
  }) async {
    return _executeRequest(() async {
      final response = await _dio.get<Object?>(
        AppConstants.usersSearchEndpoint,
        queryParameters: {'q': query.trim(), 'limit': limit, 'skip': skip},
      );
      final data = _requireJsonMap(response.data);
      return UsersPageDto.fromJson(data);
    });
  }

  @override
  Future<UserDto> fetchUserById(int id) async {
    return _executeRequest(() async {
      final response = await _dio.get<Object?>(
        '${AppConstants.usersEndpoint}/$id',
      );
      final data = _requireJsonMap(response.data);
      return UserDto.fromJson(data);
    });
  }

  @override
  Future<UserDto> createUser(Map<String, dynamic> payload) async {
    return _executeRequest(() async {
      final response = await _dio.post<Object?>(
        AppConstants.usersAddEndpoint,
        data: payload,
      );
      final data = _requireJsonMap(response.data);
      return UserDto.fromJson(data);
    });
  }

  @override
  Future<UserDto> updateUser(int id, Map<String, dynamic> payload) async {
    return _executeRequest(() async {
      final response = await _dio.put<Object?>(
        '${AppConstants.usersEndpoint}/$id',
        data: payload,
      );
      final data = _requireJsonMap(response.data);
      return UserDto.fromJson(data);
    });
  }

  @override
  Future<void> deleteUser(int id) async {
    await _executeRequest(() async {
      await _dio.delete<Object?>('${AppConstants.usersEndpoint}/$id');
    });
  }

  Future<T> _executeRequest<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      throw mapDioException(error);
    } on AppException {
      rethrow;
    } on FormatException catch (error) {
      throw ServerException('Failed to parse server response.', cause: error);
    } on TypeError catch (error) {
      throw ServerException(
        'Unexpected data format received from server.',
        cause: error,
      );
    }
  }

  Map<String, dynamic> _requireJsonMap(Object? data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw const ServerException(
      'Malformed JSON response: expected a JSON object.',
    );
  }
}

/// Riverpod provider for [ContactsRemoteDataSource].
final contactsRemoteDataSourceProvider = Provider<ContactsRemoteDataSource>((
  ref,
) {
  final dio = ref.watch(dioProvider);
  return ContactsRemoteDataSourceImpl(dio);
});
