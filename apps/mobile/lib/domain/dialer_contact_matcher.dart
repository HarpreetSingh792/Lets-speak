class DialerContactMatcher {
  static const Map<String, String> _t9 = {
    'a': '2', 'b': '2', 'c': '2',
    'd': '3', 'e': '3', 'f': '3',
    'g': '4', 'h': '4', 'i': '4',
    'j': '5', 'k': '5', 'l': '5',
    'm': '6', 'n': '6', 'o': '6',
    'p': '7', 'q': '7', 'r': '7', 's': '7',
    't': '8', 'u': '8', 'v': '8',
    'w': '9', 'x': '9', 'y': '9', 'z': '9',
  };

  static String normalizePhone(String value) {
    var digits = value.replaceAll(RegExp(r'\D'), '');
    // Treat +91 and 0-prefixed Indian numbers as the same national number.
    if ((value.trim().startsWith('+91') && digits.length >= 3) ||
        (digits.length == 12 && digits.startsWith('91'))) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return digits;
  }

  static String toT9(String value) {
    return value.toLowerCase().split('').map((character) {
      return _t9[character] ?? '';
    }).join();
  }

  static List<Map<String, dynamic>> search({
    required List<Map<String, dynamic>> contacts,
    required String query,
    int limit = 3,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final queryDigits = normalizePhone(trimmed);
    final queryLetters = trimmed.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    final digitQuery = trimmed.replaceAll(RegExp(r'\D'), '');
    final results = <Map<String, dynamic>>[];
    final seenNumbers = <String>{};

    for (final contact in contacts) {
      final name = (contact['name'] ?? '').toString();
      final number = (contact['number'] ?? '').toString();
      final normalizedNumber = normalizePhone(number);
      final normalizedName = name.toLowerCase();
      final t9Name = toT9(name);
      final phoneMatch = queryDigits.length >= 2 &&
          normalizedNumber.contains(queryDigits);
      final nameMatch = queryLetters.isNotEmpty &&
          normalizedName.contains(queryLetters);
      final t9Match = digitQuery.length >= 2 &&
          t9Name.contains(digitQuery);

      if (!phoneMatch && !nameMatch && !t9Match) continue;
      if (normalizedNumber.isNotEmpty && !seenNumbers.add(normalizedNumber)) continue;

      final prefixMatch = (queryDigits.length >= 2 &&
              normalizedNumber.startsWith(queryDigits)) ||
          (queryLetters.isNotEmpty &&
              normalizedName.startsWith(queryLetters)) ||
          (digitQuery.length >= 2 && t9Name.startsWith(digitQuery));

      results.add({
        ...contact,
        '_prefixMatch': prefixMatch,
        '_normalizedNumber': normalizedNumber,
      });
    }

    results.sort((a, b) {
      final prefixCompare = (b['_prefixMatch'] == true ? 1 : 0)
          .compareTo(a['_prefixMatch'] == true ? 1 : 0);
      if (prefixCompare != 0) return prefixCompare;

      final frequencyCompare =
          ((b['callCount'] as num?)?.toInt() ?? 0).compareTo(
        (a['callCount'] as num?)?.toInt() ?? 0,
      );
      if (frequencyCompare != 0) return frequencyCompare;

      final recentCompare =
          ((b['lastCalledAt'] as num?)?.toInt() ?? 0).compareTo(
        (a['lastCalledAt'] as num?)?.toInt() ?? 0,
      );
      if (recentCompare != 0) return recentCompare;

      return (a['name'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['name'] ?? '').toString().toLowerCase());
    });

    return results.take(limit).toList(growable: false);
  }
}
