import 'dart:convert';
import 'dart:io';

import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

/// One http(s) case from web-platform-tests' `urltestdata.json`: the input,
/// and the host and port the URL Standard reads from it, or null when the
/// standard fails it.
typedef _Case = ({String input, ({String host, int? port})? parsed});

List<_Case> _cases() => [
  for (final entry
      in jsonDecode(
        File('test/fixtures/wpt/urltestdata.json').readAsStringSync(),
      ) as List<Object?> // cast-ok: the fixture's top level is a JSON array
      )
    // An absolute http(s) input ignores the case's base.
    if (entry case {'input': final String input}
        when RegExp('^https?://').hasMatch(input))
      (
        input: input,
        parsed: switch (entry) {
          {'failure': true} => null,
          {'hostname': final String host, 'port': final String port} => (
            host: host,
            port: int.tryParse(port),
          ),
          _ => null,
        },
      ),
];

/// The port the URL Standard leaves out of [input]'s serialisation.
int _defaultPort(String input) =>
    input.toLowerCase().startsWith('https:') ? 443 : 80;

/// [host] as `Uri.host` holds it: an IPv6 address without its brackets.
String _bare(String host) =>
    host.startsWith('[') ? host.substring(1, host.length - 1) : host;

void main() {
  final cases = _cases();

  test('the fixture holds http(s) cases of both kinds', () {
    expect(cases.where((c) => c.parsed == null).length, greaterThan(50));
    expect(cases.where((c) => c.parsed != null).length, greaterThan(50));
  });

  group('Origin.parse never accepts what the URL Standard fails', () {
    for (final c in cases.where((c) => c.parsed == null)) {
      test(c.input, () => expect(Origin.parse(c.input), isNull));
    }
  });

  group('Origin.parse reads the URL Standard host, or refuses', () {
    for (final c in cases.where((c) => c.parsed != null)) {
      test(c.input, () {
        final origin = Origin.parse(c.input);
        if (origin == null) return; // stricter than the standard is allowed
        final (:host, :port) = c.parsed!;
        expect(origin.value.host, _bare(host));
        expect(origin.value.port, port ?? _defaultPort(c.input));
      });
    }
  });

  test('Origin.parse accepts the cases it is known to read', () {
    // Pinned so a change that refuses more, down to refusing everything,
    // shows here rather than passing as "stricter is allowed".
    expect(
      cases.where((c) => c.parsed != null && Origin.parse(c.input) != null),
      hasLength(45),
    );
  });
}
