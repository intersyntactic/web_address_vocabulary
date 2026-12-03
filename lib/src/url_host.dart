/// [host], as written in an http(s) address (an IPv6 address in its
/// brackets), in the URL Standard's serialisation, or null when the
/// standard's host parser fails it or it is a domain outside the labels
/// accepted here.
///
/// Every spelling of one site comes out the same: `0x7f.1`, `127.1` and
/// `2130706433` are all `127.0.0.1`, and `0:0::1` is `::1`. An `Origin`
/// built from the result is therefore compared by the site it names, and
/// is sent to exactly the host it is compared as.
///
/// A domain is accepted only as dot-separated labels of ASCII letters,
/// digits, `-` and `_`. The standard accepts more (`a!b`, `a..b`, and a
/// trailing dot, which reaches the same machine as a distinct origin:
/// `localhost.` is `localhost`); refusing them keeps one spelling per
/// domain. An IPv4 address may still end in a dot, which the standard
/// drops (`1.2.3.4.` is `1.2.3.4`). A non-ASCII
/// domain (`café.example`) is refused: write it in its `xn--` form, which
/// is compared as written.
String? canonicalHost(String host) {
  if (host.startsWith('[') && host.endsWith(']')) {
    return _ipv6(host.substring(1, host.length - 1));
  }
  // A `%` the standard can't decode stays a `%`, which no domain may hold.
  // Anything outside printable ASCII is refused before decoding, which
  // would throw on it; the standard would map some of it (`％４１` is `a`).
  if (host.isEmpty ||
      host.contains(_undecodable) ||
      host.codeUnits.any((c) => c < 0x21 || c > 0x7e)) {
    return null;
  }
  final String decoded;
  try {
    decoded = Uri.decodeComponent(host).toLowerCase();
  } on FormatException {
    return null;
  }
  if (_endsInANumber(decoded)) return _ipv4(decoded);
  return _domain.hasMatch(decoded) ? decoded : null;
}

final _undecodable = RegExp('%(?![0-9a-fA-F]{2})');

final _domain = RegExp(r'^[a-z0-9_-]+(\.[a-z0-9_-]+)*$');

/// Whether the standard reads [host] as IPv4: its last label, ignoring
/// one trailing dot, is all digits or `0x` and hex digits.
bool _endsInANumber(String host) {
  final labels = host.split('.');
  if (labels.last.isEmpty && labels.length > 1) labels.removeLast();
  return _number.hasMatch(labels.last);
}

final _number = RegExp(r'^([0-9]+|0x[0-9a-f]*)$');

/// [host] by the standard's IPv4 parser, dotted-decimal, or null when it
/// fails: up to four parts, each decimal, `0x` hex or `0`-led octal, every
/// part but the last under 256 and the last filling the remaining bytes.
String? _ipv4(String host) {
  final parts = host.split('.');
  if (parts.last.isEmpty && parts.length > 1) parts.removeLast();
  if (parts.length > 4) return null;
  final numbers = <int>[];
  for (final part in parts) {
    final number = _ipv4Number(part);
    if (number == null) return null;
    numbers.add(number);
  }
  final last = numbers.removeLast();
  if (numbers.any((n) => n > 255)) return null;
  if (last >= _byteValues[4 - numbers.length]) return null;
  var address = last;
  for (var i = 0; i < numbers.length; i++) {
    address += numbers[i] * _byteValues[3 - i];
  }
  // Arithmetic rather than shifts, which a web build does in 32 bits.
  return [
    for (var i = 3; i >= 0; i--) (address ~/ _byteValues[i] % 256).toString(),
  ].join('.');
}

/// 256 to the power of the index: the value of one unit in each byte.
const _byteValues = [1, 0x100, 0x10000, 0x1000000, 0x100000000];

/// [part] as an IPv4 number, or null when it is not one or is over 32
/// bits, which no part of an address can be. Read a digit at a time and
/// stopped at 32 bits, so a host of a million digits costs a pass.
int? _ipv4Number(String part) {
  if (part.isEmpty) return null;
  final (digits, radix) = switch (part) {
    _ when part.startsWith('0x') => (part.substring(2), 16),
    _ when part.length > 1 && part.startsWith('0') => (part.substring(1), 8),
    _ => (part, 10),
  };
  var value = 0;
  for (final unit in digits.codeUnits) {
    final digit = switch (unit) {
      >= 0x30 && <= 0x39 => unit - 0x30,
      >= 0x61 && <= 0x66 => unit - 0x61 + 10,
      _ => radix,
    };
    if (digit >= radix) return null;
    value = value * radix + digit;
    if (value > 0xffffffff) return null;
  }
  return value;
}

/// [host] by the standard's IPv6 parser and serialiser, or null when it
/// fails, as a zone (`%25eth0`) does: lowercase hex, no leading zeros, and
/// the first longest run of two or more zero pieces written as `::`.
String? _ipv6(String host) {
  final List<int> bytes;
  try {
    bytes = Uri.parseIPv6Address(host);
  } on FormatException {
    return null;
  }
  final pieces = [for (var i = 0; i < 16; i += 2) bytes[i] << 8 | bytes[i + 1]];
  var (start, length) = (-1, 1);
  for (var i = 0; i < 8; i++) {
    var run = 0;
    while (i + run < 8 && pieces[i + run] == 0) {
      run++;
    }
    if (run > length) (start, length) = (i, run);
  }
  String hex(Iterable<int> ps) => ps.map((p) => p.toRadixString(16)).join(':');
  if (start < 0) return hex(pieces);
  return '${hex(pieces.take(start))}::${hex(pieces.skip(start + length))}';
}
