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

  test('Origin.parse accepts exactly the cases it is known to read', () {
    // Pinned so a change that refuses more, down to refusing everything,
    // or swaps one accepted case for another, shows here rather than
    // passing as "stricter is allowed".
    expect({
      for (final c in cases)
        if (c.parsed != null)
          if (Origin.parse(c.input) case final origin?) c.input: '$origin',
    }, _accepted);
  });
}

/// Every http(s) case the standard parses that [Origin.parse] accepts, with
/// the origin it reads.
const _accepted = {
  'http://[2001::1]': 'http://[2001::1]',
  'http://[::127.0.0.1]': 'http://[::7f00:1]',
  'http://[0:0:0:0:0:0:13.1.68.3]': 'http://[::d01:4403]',
  'http://[2001::1]:80': 'http://[2001::1]',
  'http://www.google.com': 'http://www.google.com',
  'http://192.0x00A80001': 'http://192.168.0.1',
  'http://foo:80/': 'http://foo',
  'http://foo:81/': 'http://foo:81',
  'https://foo:443/': 'https://foo',
  'https://foo:80/': 'https://foo:80',
  'http://@www.example.com': 'http://www.example.com',
  'http://@pple.com': 'http://pple.com',
  'http://www.example2.com': 'http://www.example2.com',
  'http://ExAmPlE.CoM': 'http://example.com',
  'http://a.b.c.xn--pokxncvks': 'http://a.b.c.xn--pokxncvks',
  'http://10.0.0.xn--pokxncvks': 'http://10.0.0.xn--pokxncvks',
  'http://a.b.c.XN--pokxncvks': 'http://a.b.c.xn--pokxncvks',
  'http://a.b.c.Xn--pokxncvks': 'http://a.b.c.xn--pokxncvks',
  'http://10.0.0.XN--pokxncvks': 'http://10.0.0.xn--pokxncvks',
  'http://10.0.0.xN--pokxncvks': 'http://10.0.0.xn--pokxncvks',
  'http://%30%78%63%30%2e%30%32%35%30.01': 'http://192.168.0.1',
  'http://%30%78%63%30%2e%30%32%35%30.01%2e': 'http://192.168.0.1',
  'http://1.2.3.4/': 'http://1.2.3.4',
  'http://1.2.3.4./': 'http://1.2.3.4',
  'http://192.168.257': 'http://192.168.1.1',
  'http://192.168.257.': 'http://192.168.1.1',
  'http://192.168.257.com': 'http://192.168.257.com',
  'http://256': 'http://0.0.1.0',
  'http://256.com': 'http://256.com',
  'http://999999999': 'http://59.154.201.255',
  'http://999999999.': 'http://59.154.201.255',
  'http://999999999.com': 'http://999999999.com',
  'http://10000000000.com': 'http://10000000000.com',
  'http://4294967295': 'http://255.255.255.255',
  'http://0xffffffff': 'http://255.255.255.255',
  'https://0x.0x.0': 'https://0.0.0.0',
  'https://0x.0x.0x.0x': 'https://0.0.0.0',
  'https://00.00.00.00': 'https://0.0.0.0',
  'https://0000000000000000000000000000000000000000177.0.0.1':
      'https://127.0.0.1',
  'http://[1:0::]': 'http://[1::]',
  'http://0x7f.0.0.0x7g': 'http://0x7f.0.0.0x7g',
  'http://0X7F.0.0.0X7G': 'http://0x7f.0.0.0x7g',
  'http://[0:1:0:1:0:1:0:1]': 'http://[0:1:0:1:0:1:0:1]',
  'http://[1:0:1:0:1:0:1:0]': 'http://[1:0:1:0:1:0:1:0]',
  'https://xn--/': 'https://xn--',
};
