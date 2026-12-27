import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/domain/dialer_contact_matcher.dart';

void main() {
  group('DialerContactMatcher.normalizePhone', () {
    test('ignores spaces, punctuation, +91 and leading zero', () {
      expect(DialerContactMatcher.normalizePhone('+91 80542-57274'), '8054257274');
      expect(DialerContactMatcher.normalizePhone('080542 57274'), '8054257274');
      expect(DialerContactMatcher.normalizePhone('+91 80'), '80');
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
    test('matches any part of a phone number ignoring formatting and country code', () {
      final results = DialerContactMatcher.search(
        contacts: contacts,
        query: '+91 80542-57',
      );
      expect(results.map((row) => row['name']), contains('Mom'));
    });

    test('matches a middle substring of a national phone number', () {
      final results = DialerContactMatcher.search(
        contacts: contacts,
        query: '54257',
      );
      expect(results.map((row) => row['name']), contains('Mom'));
    });

    test('T9 prefix match is ranked before a T9 substring match', () {
      final rankingContacts = [
        {'name': 'Lavi', 'number': '11111', 'callCount': 1},
        {'name': 'My Lavi', 'number': '22222', 'callCount': 99},
      ];
      final results = DialerContactMatcher.search(
        contacts: rankingContacts,
        query: '5284',
      );
      expect(results.map((row) => row['name']).toList(), ['Lavi', 'My Lavi']);
    });

    test('ranks prefix matches before substring matches', () {
      final results = DialerContactMatcher.search(contacts: contacts, query: '805');
      expect(results.first['name'], 'Mom');
    });

    test('ranks equal match classes by call frequency then recency', () {
      final rankedContacts = [
        {'name': 'Frequent', 'number': '99911', 'callCount': 8, 'lastCalledAt': 100},
        {'name': 'Recent', 'number': '88811', 'callCount': 8, 'lastCalledAt': 300},
        {'name': 'Less frequent', 'number': '77711', 'callCount': 2, 'lastCalledAt': 900},
      ];
      final results = DialerContactMatcher.search(contacts: rankedContacts, query: '11');
      expect(results.map((row) => row['name']).toList(), ['Recent', 'Frequent', 'Less frequent']);
    });

    test('pre-indexed matcher returns the same T9 results', () {
      final matcher = DialerContactMatcher(contacts);
      expect(
        matcher.findMatches(query: '5284').map((row) => row['name']),
        contains('Lavi'),
      );
    });

    test('deduplicates differently formatted versions of one number', () {
      final duplicateContacts = [
        {'name': 'Mom', 'number': '+91 80542 57274'},
        {'name': 'Mom', 'number': '080542-57274'},
      ];
      expect(
        DialerContactMatcher.search(contacts: duplicateContacts, query: '805').length,
        1,
      );
    });

    test('returns no suggestions for an empty query', () {
      expect(DialerContactMatcher.search(contacts: contacts, query: ''), isEmpty);
    });
  });
}
