import 'package:contacts_manager/core/errors/exceptions.dart';
import 'package:contacts_manager/features/contacts/data/models/user_dto.dart';
import 'package:contacts_manager/features/contacts/data/models/users_page_dto.dart';
import 'package:contacts_manager/features/contacts/domain/entities/sync_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserDto', () {
    test('parses complete DummyJSON user JSON and converts to Contact', () {
      final json = <String, dynamic>{
        'id': 1,
        'firstName': 'Emily',
        'lastName': 'Johnson',
        'email': 'emily.johnson@x.dummyjson.com',
        'phone': '+81 965-431-3024',
        'image': 'https://dummyjson.com/icon/emilys/128',
        'address': {'address': '626 Main Street', 'city': 'Phoenix'},
        'company': {
          'name': 'Dooley, Kozey and Cronin',
          'title': 'Sales Manager',
        },
      };

      final dto = UserDto.fromJson(json);

      expect(dto.id, 1);
      expect(dto.firstName, 'Emily');
      expect(dto.lastName, 'Johnson');
      expect(dto.email, 'emily.johnson@x.dummyjson.com');
      expect(dto.phone, '+81 965-431-3024');
      expect(dto.image, 'https://dummyjson.com/icon/emilys/128');
      expect(dto.address, '626 Main Street');
      expect(dto.city, 'Phoenix');
      expect(dto.companyName, 'Dooley, Kozey and Cronin');
      expect(dto.companyTitle, 'Sales Manager');

      final timestamp = DateTime.utc(2026, 1, 1);
      final contact = dto.toEntity(updatedAt: timestamp);

      expect(contact.localId, 'remote_1');
      expect(contact.remoteId, 1);
      expect(contact.fullName, 'Emily Johnson');
      expect(contact.email, 'emily.johnson@x.dummyjson.com');
      expect(contact.formattedAddress, '626 Main Street, Phoenix');
      expect(contact.companyName, 'Dooley, Kozey and Cronin');
      expect(contact.companyTitle, 'Sales Manager');
      expect(contact.syncStatus, SyncStatus.synced);
      expect(contact.updatedAt, timestamp);
    });

    test('handles missing and null optional fields gracefully', () {
      final json = <String, dynamic>{
        'id': '42',
        'firstName': 'Alex',
        'lastName': null,
        'email': null,
        'phone': null,
        'image': null,
        'address': null,
        'company': 'not-a-map',
      };

      final dto = UserDto.fromJson(json);
      final contact = dto.toEntity();

      expect(dto.id, 42);
      expect(dto.firstName, 'Alex');
      expect(dto.lastName, '');
      expect(dto.email, '');
      expect(dto.phone, '');
      expect(dto.image, '');
      expect(dto.address, '');
      expect(dto.city, '');
      expect(dto.companyName, '');
      expect(dto.companyTitle, '');
      expect(contact.fullName, 'Alex');
      expect(contact.formattedAddress, '');
    });

    test('throws ServerException when id is missing or invalid', () {
      expect(
        () => UserDto.fromJson({'firstName': 'NoId'}),
        throwsA(isA<ServerException>()),
      );
      expect(
        () => UserDto.fromJson({'id': 'abc', 'firstName': 'BadId'}),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('UsersPageDto', () {
    test('parses paginated response and computes RemotePageResult', () {
      final json = <String, dynamic>{
        'users': [
          {'id': 1, 'firstName': 'Emily', 'lastName': 'Johnson'},
          {'id': 2, 'firstName': 'Michael', 'lastName': 'Williams'},
        ],
        'total': 50,
        'skip': 20,
        'limit': 20,
      };

      final page = UsersPageDto.fromJson(json);
      final result = page.toRemotePageResult();

      expect(page.users.length, 2);
      expect(result.fetchedCount, 2);
      expect(result.total, 50);
      expect(result.skip, 20);
      expect(result.limit, 20);
      expect(result.hasMore, isTrue);
    });

    test('throws ServerException when users field is missing or malformed', () {
      expect(
        () => UsersPageDto.fromJson({'total': 10}),
        throwsA(isA<ServerException>()),
      );
      expect(
        () => UsersPageDto.fromJson({
          'users': ['not-a-map'],
        }),
        throwsA(isA<ServerException>()),
      );
    });
  });
}
