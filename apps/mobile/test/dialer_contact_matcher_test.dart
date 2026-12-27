import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/domain/dialer_contact_matcher.dart';

void main() {
  group('DialerContactMatcher.normalizePhone', () {
    test('ignores spaces, punctuation, +91 and leading zero', () {
      expect(DialerContactMatcher.normalizePhone('+91 80542-57274'), '8054257274');
      expect(DialerContactMatcher.normalizePhone('080542 57274'), '8054257274');
    });
  });

  group('DialerContactMatcher.toT9', () {
    test('maps a contact name to its keypad digits', () {
      expect(DialerContactMatcher.toT9('Lavi'), '5284');
    });
  });

  group('DialerContactMatcher.search', () {
    final contacts = [
      {'name': 'Lavi', 'number': '+91 99999 11111', 'callCount': 2, 'lastCalledAt': 100},
      {'name': 'Mom', 'number': '80542 57274', 'callCount': 8, 'lastCalledAt': 200},
      {'name': 'Lavish', 'number': '70000 00000', 'callCount': 5, 'lastCalledAt': 300},
    ];

    test('matches a name by T9 digits', () {
      final results = DialerContactMatcher.search(contacts: contacts, query: '5284');
      expect(results.map((row) => row['name']), contains('Lavi'));
    });

    test('ranks prefix matches before substring matches', () {
      final results = DialerContactMatcher.search(contacts: contacts, query: '805');
      expect(results.first['name'], 'Mom');
    });

    test('ranks equal match classes by call frequency then recency', () {
      final results = DialerContactMatcher.search(contacts: contacts, query: '11');
      expect(results.first['name'], 'Lavi');
    });

    test('returns no suggestions for an empty query', () {
      expect(DialerContactMatcher.search(contacts: contacts, query: ''), isEmpty);
    });
  });
}
