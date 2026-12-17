/// [text] with every `%` escape decoded and the bytes read as UTF-8, or
/// null when it is not ASCII, an escape is not `%` and two hex digits, or
/// the bytes are not UTF-8. It never throws, where `Uri.decodeComponent`
/// throws an `ArgumentError` or a `FormatException` on the same inputs.
String? percentDecoded(String text) {
  final bytes = <int>[];
  final units = text.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit > 0x7f) return null;
    if (unit != _percent) {
      bytes.add(unit);
      continue;
    }
    if (i + 2 >= units.length) return null;
    final high = _hexValue(units[i + 1]);
    final low = _hexValue(units[i + 2]);
    if (high == null || low == null) return null;
    bytes.add(high * 16 + low);
    i += 2;
  }
  return _utf8Decoded(bytes);
}

const _percent = 0x25;

int? _hexValue(int unit) => switch (unit) {
  >= 0x30 && <= 0x39 => unit - 0x30,
  >= 0x41 && <= 0x46 => unit - 0x41 + 10,
  >= 0x61 && <= 0x66 => unit - 0x61 + 10,
  _ => null,
};

/// [bytes] read as UTF-8 (RFC 3629), or null when they are not: a byte that
/// starts no sequence, a sequence cut short, an overlong form, a surrogate,
/// or a code point past U+10FFFF.
String? _utf8Decoded(List<int> bytes) {
  final codePoints = <int>[];
  var i = 0;
  while (i < bytes.length) {
    final first = bytes[i];
    final (length, smallest, value) = switch (first) {
      < 0x80 => (1, 0, first),
      >= 0xc2 && <= 0xdf => (2, 0x80, first & 0x1f),
      >= 0xe0 && <= 0xef => (3, 0x800, first & 0x0f),
      >= 0xf0 && <= 0xf4 => (4, 0x10000, first & 0x07),
      _ => (0, 0, 0),
    };
    if (length == 0 || i + length > bytes.length) return null;
    var codePoint = value;
    for (var k = 1; k < length; k++) {
      final next = bytes[i + k];
      if (next & 0xc0 != 0x80) return null;
      codePoint = codePoint << 6 | next & 0x3f;
    }
    if (codePoint < smallest ||
        codePoint > 0x10ffff ||
        (codePoint >= 0xd800 && codePoint <= 0xdfff)) {
      return null;
    }
    codePoints.add(codePoint);
    i += length;
  }
  return String.fromCharCodes(codePoints);
}
