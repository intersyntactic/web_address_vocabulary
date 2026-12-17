import 'dart:math';

import 'package:is_web_address_vocabulary/src/percent_decoding.dart';
import 'package:test/test.dart';

/// What `Uri.decodeComponent` makes of [text], or null where it throws.
String? _sdkDecoded(String text) {
  try {
    return Uri.decodeComponent(text);
  } on Object {
    return null;
  }
}

String _escaped(Iterable<int> bytes) => bytes
    .map((b) => '%${b.toRadixString(16).padLeft(2, '0').toUpperCase()}')
    .join();

/// Checks [texts] decode as the SDK decodes them, except one that starts
/// with a byte order mark, which the SDK drops and a URL keeps.
void _agrees(Iterable<String> texts) {
  final disagreements = [
    for (final text in texts)
      if (!text.toUpperCase().startsWith(_byteOrderMark) &&
          percentDecoded(text) != _sdkDecoded(text))
        '$text: ${percentDecoded(text)} vs ${_sdkDecoded(text)}',
  ];
  expect(disagreements.take(10), isEmpty);
}

const _byteOrderMark = '%EF%BB%BF';

void main() {
  group('agrees with Uri.decodeComponent on ASCII text', () {
    test('every single byte', () {
      _agrees([
        for (var b = 0; b < 256; b++) _escaped([b]),
      ]);
    });

    test('every pair of bytes', () {
      _agrees([
        for (var a = 0; a < 256; a++)
          for (var b = 0; b < 256; b++) _escaped([a, b]),
      ]);
    });

    test('every three-byte sequence that starts one', () {
      _agrees([
        for (var a = 0xe0; a < 0x100; a++)
          for (var b = 0x70; b < 0xd0; b++)
            for (var c = 0x70; c < 0xd0; c++) _escaped([a, b, c]),
      ]);
    });

    test('four-byte sequences, and longer runs, chosen at random', () {
      final random = Random(65150);
      int continuationOrNot() =>
          random.nextBool() ? 0x80 + random.nextInt(64) : random.nextInt(256);
      _agrees([
        for (var n = 0; n < 50000; n++)
          _escaped([
            0xf0 + random.nextInt(16),
            continuationOrNot(),
            continuationOrNot(),
            continuationOrNot(),
          ]),
        for (var n = 0; n < 20000; n++)
          _escaped([for (var k = 0; k < 1 + n % 9; k++) random.nextInt(256)]),
      ]);
    });

    test('escapes mixed with plain text, in either case', () {
      _agrees([
        'a',
        '',
        '19%3Aabc%40thread.v2',
        '%c3%a9',
        '%C3%A9',
        'caf%C3%A9',
        '%e2%82%ac and %F0%9F%98%80',
        '%2F%2e%25',
        '+',
      ]);
    });
  });

  test('keeps a leading byte order mark, as a URL path does, where the SDK '
      'drops it', () {
    expect(percentDecoded('${_byteOrderMark}a'), '\u{feff}a');
    expect(_sdkDecoded('${_byteOrderMark}a'), 'a');
  });

  test('refuses an escape that is not % and two hex digits, '
      'where the SDK throws', () {
    for (final text in ['%', '%4', 'a%', '%zz', '%4g', '%%41', '%-1', '% 4']) {
      expect(percentDecoded(text), isNull, reason: text);
      expect(_sdkDecoded(text), isNull, reason: text);
    }
  });

  test('refuses text outside ASCII, which a URL standard host maps', () {
    for (final text in ['é', 'café', '％４１', 'a\u{d800}', '%41é']) {
      expect(percentDecoded(text), isNull, reason: text);
    }
  });
}
