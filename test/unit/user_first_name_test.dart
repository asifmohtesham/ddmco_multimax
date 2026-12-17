import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:multimax/app/data/models/user_model.dart';

void main() {
  group('User.firstName', () {
    test('fromJson keeps a multi-word first_name whole', () {
      final user = User.fromJson({
        'name': 'asif@example.com',
        'full_name': 'Muhammad Asif Mohtesham',
        'first_name': 'Muhammad Asif',
        'email': 'asif@example.com',
      });
      expect(user.firstName, 'Muhammad Asif');
      expect(user.name, 'Muhammad Asif Mohtesham');
    });

    test('toJson → fromJson round trip keeps first_name', () {
      final user = User(
        id: 'asif@example.com',
        name: 'Muhammad Asif Mohtesham',
        firstName: 'Muhammad Asif',
        email: 'asif@example.com',
        roles: const ['Stock User'],
      );
      final json = user.toJson();
      expect(json['first_name'], 'Muhammad Asif');
      final back = User.fromJson(json);
      expect(back.firstName, 'Muhammad Asif');
      expect(back.roles, ['Stock User']);
    });

    test('an old cached user without first_name still loads', () {
      final user = User.fromJson({
        'name': 'asif@example.com',
        'full_name': 'Muhammad Asif Mohtesham',
        'email': 'asif@example.com',
        'roles': [
          {'role': 'Stock User'},
        ],
      });
      expect(user.firstName, isNull);
      expect(user.name, 'Muhammad Asif Mohtesham');
    });

    test('copyWith keeps or replaces firstName', () {
      final user = User(
        id: 'a', name: 'A B', firstName: 'A', email: 'a', roles: const []);
      expect(user.copyWith(name: 'X').firstName, 'A');
      expect(user.copyWith(firstName: 'Muhammad Asif').firstName,
          'Muhammad Asif');
    });
  });

  group('User.greetingName', () {
    User u(String name, String? first) =>
        User(id: 'a', name: name, firstName: first, email: 'a', roles: const []);

    test('is the whole First Name', () {
      expect(u('Muhammad Asif Mohtesham', 'Muhammad Asif').greetingName,
          'Muhammad Asif');
    });

    test('trims the First Name', () {
      expect(u('Muhammad Asif Mohtesham', '  Muhammad Asif ').greetingName,
          'Muhammad Asif');
    });

    test('falls back to the whole full name, not its first word', () {
      expect(u('Muhammad Asif Mohtesham', null).greetingName,
          'Muhammad Asif Mohtesham');
      expect(u('Muhammad Asif Mohtesham', '   ').greetingName,
          'Muhammad Asif Mohtesham');
    });
  });

  test('the Dashboard greeting uses greetingName, not the first word', () {
    final src =
        File('lib/app/modules/home/home_screen.dart').readAsStringSync();
    expect(src, contains('user?.greetingName'));
    expect(src, isNot(contains("fullName.split(' ').first")));
  });
}
