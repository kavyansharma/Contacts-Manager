import 'package:contacts_manager/core/constants/app_constants.dart';
import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/features/contacts/data/datasources/remote/contacts_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockDio extends Mock implements Dio {}

void main() {
  late MockDio mockDio;
  late ContactsRemoteDataSourceImpl dataSource;

  setUp(() {
    mockDio = MockDio();
    dataSource = ContactsRemoteDataSourceImpl(mockDio);
  });

  group('ContactsRemoteDataSourceImpl', () {
    test(
      'fetchUsers sends limit and skip query parameters and parses page',
      () async {
        when(
          () => mockDio.get<Object?>(
            AppConstants.usersEndpoint,
            queryParameters: {'limit': 20, 'skip': 40},
          ),
        ).thenAnswer(
          (_) async => Response<Object?>(
            requestOptions: RequestOptions(path: AppConstants.usersEndpoint),
            statusCode: 200,
            data: {
              'users': [
                {
                  'id': 41,
                  'firstName': 'Sophia',
                  'lastName': 'Brown',
                  'email': 'sophia@example.com',
                },
              ],
              'total': 100,
              'skip': 40,
              'limit': 20,
            },
          ),
        );

        final page = await dataSource.fetchUsers(limit: 20, skip: 40);

        expect(page.users.length, 1);
        expect(page.users.first.id, 41);
        expect(page.users.first.firstName, 'Sophia');
        expect(page.total, 100);
        expect(page.skip, 40);
        expect(page.limit, 20);
        verify(
          () => mockDio.get<Object?>(
            AppConstants.usersEndpoint,
            queryParameters: {'limit': 20, 'skip': 40},
          ),
        ).called(1);
      },
    );

    test(
      'searchUsers sends trimmed query parameter to /users/search',
      () async {
        when(
          () => mockDio.get<Object?>(
            AppConstants.usersSearchEndpoint,
            queryParameters: {'q': 'Emily', 'limit': 20, 'skip': 0},
          ),
        ).thenAnswer(
          (_) async => Response<Object?>(
            requestOptions: RequestOptions(
              path: AppConstants.usersSearchEndpoint,
            ),
            statusCode: 200,
            data: {
              'users': [
                {'id': 1, 'firstName': 'Emily', 'lastName': 'Johnson'},
              ],
              'total': 1,
              'skip': 0,
              'limit': 20,
            },
          ),
        );

        final page = await dataSource.searchUsers('  Emily  ');

        expect(page.users.single.firstName, 'Emily');
        verify(
          () => mockDio.get<Object?>(
            AppConstants.usersSearchEndpoint,
            queryParameters: {'q': 'Emily', 'limit': 20, 'skip': 0},
          ),
        ).called(1);
      },
    );

    test('fetchUserById requests /users/{id} and parses UserDto', () async {
      when(() => mockDio.get<Object?>('/users/7')).thenAnswer(
        (_) async => Response<Object?>(
          requestOptions: RequestOptions(path: '/users/7'),
          statusCode: 200,
          data: {
            'id': 7,
            'firstName': 'Liam',
            'lastName': 'Davis',
            'phone': '+1 555-0107',
          },
        ),
      );

      final user = await dataSource.fetchUserById(7);

      expect(user.id, 7);
      expect(user.firstName, 'Liam');
      expect(user.phone, '+1 555-0107');
    });

    test('maps connectionTimeout to RequestTimeoutException', () async {
      when(
        () => mockDio.get<Object?>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: AppConstants.usersEndpoint),
          type: DioExceptionType.connectionTimeout,
        ),
      );

      expect(
        () => dataSource.fetchUsers(),
        throwsA(isA<RequestTimeoutException>()),
      );
    });

    test('maps connectionError to NetworkException', () async {
      when(
        () => mockDio.get<Object?>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: AppConstants.usersEndpoint),
          type: DioExceptionType.connectionError,
        ),
      );

      expect(() => dataSource.fetchUsers(), throwsA(isA<NetworkException>()));
    });

    test('maps 404 badResponse to NotFoundException', () async {
      final requestOptions = RequestOptions(path: '/users/9999');
      when(() => mockDio.get<Object?>('/users/9999')).thenThrow(
        DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.badResponse,
          response: Response<Object?>(
            requestOptions: requestOptions,
            statusCode: 404,
            data: {'message': "User with id '9999' not found"},
          ),
        ),
      );

      expect(
        () => dataSource.fetchUserById(9999),
        throwsA(
          isA<NotFoundException>().having(
            (e) => e.message,
            'message',
            "User with id '9999' not found",
          ),
        ),
      );
    });

    test('maps 500 badResponse to ServerException with statusCode', () async {
      final requestOptions = RequestOptions(path: AppConstants.usersEndpoint);
      when(
        () => mockDio.get<Object?>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenThrow(
        DioException(
          requestOptions: requestOptions,
          type: DioExceptionType.badResponse,
          response: Response<Object?>(
            requestOptions: requestOptions,
            statusCode: 500,
            data: {'message': 'Internal Server Error'},
          ),
        ),
      );

      expect(
        () => dataSource.fetchUsers(),
        throwsA(
          isA<ServerException>()
              .having((e) => e.statusCode, 'statusCode', 500)
              .having((e) => e.message, 'message', 'Internal Server Error'),
        ),
      );
    });

    test('throws ServerException on malformed non-map JSON response', () async {
      when(
        () => mockDio.get<Object?>(
          any(),
          queryParameters: any(named: 'queryParameters'),
        ),
      ).thenAnswer(
        (_) async => Response<Object?>(
          requestOptions: RequestOptions(path: AppConstants.usersEndpoint),
          statusCode: 200,
          data: '<html>not json</html>',
        ),
      );

      expect(() => dataSource.fetchUsers(), throwsA(isA<ServerException>()));
    });

    test('createUser sends POST to /users/add and returns UserDto', () async {
      final payload = {'firstName': 'Ada', 'lastName': 'Lovelace'};
      when(
        () =>
            mockDio.post<Object?>(AppConstants.usersAddEndpoint, data: payload),
      ).thenAnswer(
        (_) async => Response<Object?>(
          requestOptions: RequestOptions(path: AppConstants.usersAddEndpoint),
          statusCode: 201,
          data: {'id': 209, 'firstName': 'Ada', 'lastName': 'Lovelace'},
        ),
      );

      final created = await dataSource.createUser(payload);

      expect(created.id, 209);
      expect(created.firstName, 'Ada');
    });

    test('updateUser sends PUT to /users/{id} and returns UserDto', () async {
      final payload = {'firstName': 'Updated'};
      when(() => mockDio.put<Object?>('/users/7', data: payload)).thenAnswer(
        (_) async => Response<Object?>(
          requestOptions: RequestOptions(path: '/users/7'),
          statusCode: 200,
          data: {'id': 7, 'firstName': 'Updated'},
        ),
      );

      final updated = await dataSource.updateUser(7, payload);

      expect(updated.id, 7);
      expect(updated.firstName, 'Updated');
    });

    test('deleteUser sends DELETE to /users/{id}', () async {
      when(() => mockDio.delete<Object?>('/users/7')).thenAnswer(
        (_) async => Response<Object?>(
          requestOptions: RequestOptions(path: '/users/7'),
          statusCode: 200,
          data: {'id': 7, 'isDeleted': true},
        ),
      );

      await dataSource.deleteUser(7);
      verify(() => mockDio.delete<Object?>('/users/7')).called(1);
    });
  });
}
