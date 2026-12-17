import 'dart:math';

import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

/// Characters that mean something to a host or port, plus some that a
/// decoder or a number parser could trip on.
const _fuzzAlphabet = [
  'a',
  'Z',
  '0',
  '7',
  '9',
  'x',
  'f',
  '.',
  ':',
  '[',
  ']',
  '%',
  '%2',
  '%zz',
  '%41',
  '%FF',
  '@',
  '/',
  '\\',
  '+',
  '-',
  '_',
  ' ',
  '\t',
  ' ',
  'é',
  '％',
  '０',
  '。',
  '::',
  '255',
  '0x',
  '99999999999999999999',
  '\u{1F4A9}',
];

void main() {
  group('Origin.parse', () {
    test('refuses an escaped byte order mark in a host', () {
      expect(Origin.parse('https://%EF%BB%BFa.example'), isNull);
    });

    test('refuses an escaped non-ASCII host that lowercases to ASCII', () {
      // U+212A KELVIN SIGN lowercases to an ASCII k, and on the VM U+0130
      // (capital I with a dot) to an ASCII i, a host the URL Standard maps
      // elsewhere.
      expect(Origin.parse('https://%E2%84%AA.example'), isNull);
      expect(Origin.parse('https://%C4%B0.example'), isNull);
    });

    test('accepts ports 1 to 65535, and keeps the default', () {
      expect(Origin.parse('https://a.example:1')?.value.port, 1);
      expect(Origin.parse('https://a.example:65535')?.value.port, 65535);
      expect(Origin.parse('https://a.example')?.value.port, 443);
      expect(Origin.parse('http://a.example')?.value.port, 80);
      expect(Origin.parse('https://a.example:')?.value.port, 443);
    });

    test('refuses a port that is not decimal digits, though Uri reads it', () {
      for (final raw in [
        'https://a.example:+80',
        'https://a.example:0x1BB/',
        'http://a.example:0x50/',
        'https://a.example:0x00000050/',
        'https://a.example: 80/',
        'https://a.example:80 /',
        'https://a.example:\t80/',
        'https://a.example:80\n/',
        'https://a.example: 80/',
      ]) {
        expect(Origin.parse(raw), isNull, reason: raw);
      }
      expect(Origin.parse('https://a.example:0443')?.value.port, 443);
    });

    test('canonicalises every spelling of one site to one Origin', () {
      final loopback = Origin.parse('https://127.0.0.1');
      for (final raw in [
        'https://0x7f.1',
        'https://127.1',
        'https://2130706433',
        'https://0177.0.0.1',
      ]) {
        expect(Origin.parse(raw), loopback, reason: raw);
      }
      // Above 2^31, where 32-bit shifts on the web would wrap.
      expect(
        Origin.parse('https://0xffffffff'),
        Origin.parse('https://255.255.255.255'),
      );
      expect(
        Origin.parse('https://3232235777'),
        Origin.parse('https://192.168.1.1'),
      );
      expect(Origin.parse('https://[0:0::1]'), Origin.parse('https://[::1]'));
      expect(
        Origin.parse('https://A.Example'),
        Origin.parse('https://a.example'),
      );
      expect(Origin.parse('https://1.2.3.4.'), Origin.parse('https://1.2.3.4'));
    });

    test('refuses a domain with a trailing dot, another name for it', () {
      expect(Origin.parse('https://a.example.'), isNull);
      expect(Origin.parse('http://localhost.'), isNull);
      expect(Origin.parse('http://localhost.:8080'), isNull);
    });

    test('reads a host of a million digits in linear time', () {
      final watch = Stopwatch()..start();
      expect(Origin.parse('https://${'9' * 1000000}'), isNull);
      expect(
        Origin.parse('https://${'0' * 1000000}1'),
        Origin.parse('https://0.0.0.1'),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('never throws, whatever the host and port', () {
      final random = Random(20261203);
      for (var i = 0; i < 20000; i++) {
        String pick() => _fuzzAlphabet[random.nextInt(_fuzzAlphabet.length)];
        final host = List.generate(1 + random.nextInt(8), (_) => pick()).join();
        final port = random.nextBool() ? ':${pick()}${pick()}' : '';
        final raw = 'http${random.nextBool() ? 's' : ''}://$host$port';
        expect(() => Origin.parse(raw), returnsNormally, reason: raw);
      }
    });

    test('refuses a port outside 1 to 65535 with null, never a throw', () {
      for (final port in [
        '0',
        '65536',
        '9223372036854775807',
        '99999999999999999999',
      ]) {
        expect(Origin.parse('https://a.example:$port'), isNull, reason: port);
      }
    });
  });

  group('WebPath.parse', () {
    test('accepts an ordinary path', () {
      expect(
        WebPath.parse('/v3/conversations/abc/activities')?.value,
        '/v3/conversations/abc/activities',
      );
    });

    test('the empty string is root, the bare site', () {
      expect(WebPath.root.value, '');
      expect(WebPath.parse(''), WebPath.root);
    });

    test('refuses a path with no leading slash', () {
      expect(WebPath.parse('v3/conversations'), isNull);
      expect(WebPath.parse(' '), isNull);
    });

    test('refuses a protocol-relative path', () {
      expect(WebPath.parse('//evil.example/x'), isNull);
    });

    test('refuses an authority-smuggling @', () {
      expect(WebPath.parse('/@evil.example/x'), isNull);
      expect(WebPath.parse('/x@evil.example'), isNull);
    });

    test('refuses a .. segment', () {
      expect(WebPath.parse('/a/../b'), isNull);
      expect(WebPath.parse('/..'), isNull);
    });

    test('refuses an escaped dot segment a parser would collapse', () {
      expect(WebPath.parse('/v1.0/drives/abc/%2e%2e/xyz/items'), isNull);
      expect(WebPath.parse('/v1.0/drives/abc/%2E%2E/xyz/items'), isNull);
      expect(WebPath.parse('/a/.%2E/b'), isNull);
      expect(WebPath.parse('/a/%2E./b'), isNull);
      expect(WebPath.parse('/a/./b'), isNull);
      expect(WebPath.parse('/a/.'), isNull);
      expect(WebPath.parse('/x%2F%2E%2E%2F'), isNull);
    });

    test('refuses a %25 a second decode would turn into structure', () {
      for (final escape in ['2e', '2E', '2f', '2F', '5c', '5C', '25']) {
        expect(WebPath.parse('/a/%25$escape/b'), isNull, reason: escape);
      }
      expect(WebPath.parse('/abc/%252e%252e/xyz'), isNull);
      expect(WebPath.parse('/abc/%252E%252e/xyz'), isNull);
    });

    test('accepts any other %25, an ordinary percent', () {
      final name = Uri.encodeComponent('50% budget.docx');
      expect(name, '50%25%20budget.docx');
      expect(WebPath.parse('/f:/$name:/content'), isNotNull);
      expect(WebPath.parse('/a%25b'), isNotNull);
      expect(WebPath.parse('/a%252'), isNotNull);
    });

    test('refuses an escape a parser would rewrite', () {
      expect(WebPath.parse('/a%2fb'), isNull);
      expect(WebPath.parse('/a b'), isNull);
      expect(WebPath.parse('/ä'), isNull);
    });

    test('accepts uppercase escapes with no dot', () {
      expect(WebPath.parse('/a%2Fb')?.value, '/a%2Fb');
      expect(
        WebPath.parse(
          '/amer/v3/conversations/${Uri.encodeComponent('19:abc@thread.tacv2')}'
          '/activities',
        ),
        isNotNull,
      );
    });

    test('accepts a query a parser leaves as it is', () {
      const listing =
          r'/v1.0/drives/d/root:/f:/children'
          r'?$select=name,size,lastModifiedDateTime,folder';
      expect(WebPath.parse(listing)?.value, listing);
    });

    test('refuses a query a parser would rewrite, and a fragment', () {
      expect(WebPath.parse(r'/a?$filter=name eq 1'), isNull);
      expect(WebPath.parse('/a?x=%2e'), isNull);
      expect(WebPath.parse('/a?x=1#f'), isNull);
      expect(WebPath.parse('/a#f'), isNull);
    });

    test('equality is by value', () {
      expect(WebPath.parse('/a'), WebPath.parse('/a'));
      expect(WebPath.parse('/a'), isNot(WebPath.parse('/b')));
    });
  });

  group('PathPrefix', () {
    PathPrefix prefix(String raw) => PathPrefix.parse(raw)!;
    WebPath path(String raw) => WebPath.parse(raw)!;

    test('accepts a prefix that starts and ends with / and keeps it', () {
      expect(prefix('/v1.0/drives/d/').value, '/v1.0/drives/d/');
      expect(prefix('/').value, '/');
    });

    test('refuses one with no trailing /, a query, or an unsafe path', () {
      for (final raw in [
        '',
        'a/',
        '/a',
        '/a/?x=1/',
        '/a/%2e%2e/',
        '/@evil/',
        '//evil/',
        '/a/%C3/',
        '/a/%ZZ/',
        '/a/%/',
      ]) {
        expect(PathPrefix.parse(raw), isNull, reason: raw);
      }
    });

    test('covers paths under it at a segment boundary', () {
      final drive = prefix('/drives/abc/');
      expect(drive.covers(path('/drives/abc/')), isTrue);
      expect(drive.covers(path('/drives/abc/items/1')), isTrue);
      expect(drive.covers(path('/drives/abc/items?\$top=5')), isTrue);
      expect(drive.covers(path('/drives/abcdef/')), isFalse);
      expect(drive.covers(path('/drives/abc')), isFalse, reason: 'itself');
      expect(drive.covers(path('/drives/')), isFalse);
      expect(drive.covers(path('/other/abc/x')), isFalse);
    });

    test('keeps a byte order mark that starts a segment', () {
      expect(prefix('/a/').covers(path('/%EF%BB%BFa/x')), isFalse);
      expect(prefix('/%EF%BB%BFa/').covers(path('/%EF%BB%BFa/x')), isTrue);
    });

    test('compares segments canonically, either spelling', () {
      final graph = prefix('/v1.0/drives/d/root:/Shared/');
      expect(
        graph.covers(path('/v1.0/drives/d/root:/Shared/a.docx:/content')),
        isTrue,
      );
      expect(graph.covers(path('/v1.0/drives/d/root%3A/Shared/x')), isTrue);
      final teams = prefix('/amer/v3/conversations/19%3Aabc%40thread.v2/');
      expect(
        teams.covers(path('/amer/v3/conversations/19:abc%40thread.v2/x')),
        isTrue,
      );
      expect(prefix('/a/19:x/'), prefix('/a/19%3Ax/'));
      expect(prefix('/a/19:x/').hashCode, prefix('/a/19%3Ax/').hashCode);
    });

    test('an escaped / stays inside its segment', () {
      expect(prefix('/a/').covers(path('/a%2Fb/c')), isFalse);
      expect(prefix('/a%2Fb/').covers(path('/a/b/c')), isFalse);
      expect(prefix('/a%2Fb/').covers(path('/a%2Fb/c')), isTrue);
    });

    test('does not cover a path whose segment does not decode', () {
      expect(prefix('/a/').covers(path('/a/%C3')), isFalse);
    });

    test('/ is the whole site, root included', () {
      expect(prefix('/').covers(path('/anything/at/all')), isTrue);
      expect(prefix('/').covers(WebPath.root), isTrue);
    });
  });

  group('AddressPrefix', () {
    final teams = Origin.parse('https://smba.trafficmanager.net')!;
    final other = Origin.parse('https://evil.example')!;
    final endpoint = AddressPrefix.of(
      teams,
      PathPrefix.parse('/amer/v3/conversations/c/')!,
    );

    test('covers a path under its prefix on its own origin only', () {
      final reply = WebPath.parse('/amer/v3/conversations/c/activities')!;
      expect(endpoint.covers(teams, reply), isTrue);
      expect(endpoint.covers(other, reply), isFalse);
      expect(
        endpoint.covers(teams, WebPath.parse('/amer/v3/conversations/d/x')!),
        isFalse,
      );
    });

    test('equality is by origin and canonical prefix', () {
      expect(
        endpoint,
        AddressPrefix.of(teams, PathPrefix.parse('/amer/v3/conversations/c/')!),
      );
      expect(
        endpoint,
        isNot(
          AddressPrefix.of(
            other,
            PathPrefix.parse('/amer/v3/conversations/c/')!,
          ),
        ),
      );
    });
  });

  group('HttpsOrigin', () {
    test('of keeps an https origin and refuses an http one', () {
      final https = Origin.parse('https://a.example')!;
      expect(HttpsOrigin.of(https)?.origin, https);
      expect(HttpsOrigin.of(Origin.parse('http://a.example')!), isNull);
    });

    test('parse reads an https site in any spelling Origin accepts', () {
      expect(
        HttpsOrigin.parse('HTTPS://0x7f.1:443/'),
        HttpsOrigin.parse('https://127.0.0.1'),
      );
      expect(HttpsOrigin.parse('https://127.0.0.1'), isNotNull);
    });

    test('parse refuses http, and anything Origin refuses', () {
      for (final raw in [
        'http://a.example',
        'https://a.example/path',
        'https://localhost.',
        'ftp://a.example',
        '',
      ]) {
        expect(HttpsOrigin.parse(raw), isNull, reason: raw);
      }
    });

    test('is equal by its origin, and never to a plain Origin', () {
      final origin = Origin.parse('https://a.example')!;
      final a = HttpsOrigin.of(origin)!;
      expect(a, HttpsOrigin.parse('https://a.example:443'));
      expect(a.hashCode, HttpsOrigin.parse('https://a.example')!.hashCode);
      expect(a, isNot(HttpsOrigin.parse('https://b.example')));
      expect(a == (origin as Object), isFalse);
      expect((origin as Object) == a, isFalse);
      expect({a}.contains(HttpsOrigin.of(origin)), isTrue);
    });

    test('writes itself as its origin does', () {
      expect('${HttpsOrigin.parse('https://a.example')}', 'https://a.example');
    });
  });
}
