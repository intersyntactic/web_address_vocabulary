import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_address_vocabulary/src/refusal_boundary.dart';
import 'package:test/test.dart';

/// [object] as a decoded [JsonObject] at the root, so a field read from it
/// has the key as its path. The caller reads the field, since checked_json
/// takes only a constant key.
JsonObject _object(Map<String, Object?> object) =>
    JsonValue.decode(jsonEncode(object)).asObject();

/// The [FormatException] [decode] throws, with the stack trace it carries.
(FormatException, StackTrace) _refusalOf(void Function() decode) {
  try {
    decode();
  } on FormatException catch (refusal, stackTrace) {
    return (refusal, stackTrace);
  }
  fail('decoded without a refusal');
}

Matcher _refusal(String message) => throwsA(
  isA<JsonFieldException>()
      .having((e) => e.message, 'message', message)
      .having((e) => e.source, 'source', isNull),
);

/// An exception that is neither a [FormatException] nor an [Error].
final class _OtherException implements Exception {
  _OtherException(this.text);

  final String text;

  @override
  String toString() => text;
}

void main() {
  group('Origin', () {
    test('round-trips', () {
      final origin = Origin.parse('https://api.example.com')!;
      expect(decodeOrigin(JsonValue.parse(encodeOrigin(origin))), origin);
    });

    test('refuses a non-origin string', () {
      expect(
        () => decodeOrigin(JsonValue.parse('not a url')),
        _refusal('the value is not an origin'),
      );
    });

    test('refuses a value that is not a string', () {
      expect(
        () => decodeOrigin(_object({'origin': 3}).value('origin')),
        _refusal('`origin` is not an origin'),
      );
    });
  });

  group('WebPath', () {
    test('round-trips an ordinary path', () {
      final path = WebPath.parse('/a/b')!;
      expect(decodeWebPath(JsonValue.parse(encodeWebPath(path))), path);
    });

    test('round-trips root', () {
      expect(
        decodeWebPath(JsonValue.parse(encodeWebPath(WebPath.root))),
        WebPath.root,
      );
    });

    test('refuses an unsafe path', () {
      for (final unsafe in ['/../x', '/@evil.example', '/a/%2e%2e/b']) {
        expect(
          () => decodeWebPath(JsonValue.parse(unsafe)),
          _refusal('the value is not a web path'),
        );
      }
    });
  });

  group('PathPrefix', () {
    test('round-trips as the bare string, as written', () {
      final prefix = PathPrefix.parse('/a/19:x/')!;
      expect(encodePathPrefix(prefix), '/a/19:x/');
      expect(
        decodePathPrefix(JsonValue.parse(encodePathPrefix(prefix))).value,
        '/a/19:x/',
      );
    });

    test('refuses one that is not a path prefix', () {
      expect(
        () => decodePathPrefix(JsonValue.parse('/a')),
        _refusal('the value is not a path prefix'),
      );
      expect(
        () => decodePathPrefix(JsonValue.parse(3)),
        _refusal('the value is not a path prefix'),
      );
    });
  });

  group('AddressPrefix', () {
    test('round-trips through JSON text', () {
      final prefix = AddressPrefix.of(
        Origin.parse('https://graph.microsoft.com')!,
        PathPrefix.parse('/v1.0/drives/d/')!,
      );
      expect(
        decodeAddressPrefix(
          JsonValue.decode(jsonEncode(encodeAddressPrefix(prefix))),
        ),
        prefix,
      );
    });

    test('refuses a missing part, naming the whole path', () {
      expect(
        () => decodeAddressPrefix(
          _object({
            'under': {'origin': 'https://a.example'},
          }).value('under'),
        ),
        _refusal('`under.pathPrefix` is not present'),
      );
    });

    test('refuses an invalid part, naming the whole path', () {
      expect(
        () => decodeAddressPrefix(
          _object({
            'under': {'origin': 'not a site', 'pathPrefix': '/a/'},
          }).value('under'),
        ),
        _refusal('`under.origin` is not an origin'),
      );
    });

    test('refuses one that is not an object', () {
      expect(
        () => decodeAddressPrefix(
          _object({'under': 'https://a/'}).value('under'),
        ),
        _refusal('`under` is not an object'),
      );
    });

    test('refuses a key it does not expect, without naming it', () {
      const key = 'https://a.example/download?tempauth=SECRET';
      expect(
        () => decodeAddressPrefix(
          _object({
            'under': {
              'origin': 'https://a.example',
              'pathPrefix': '/a/',
              key: 1,
            },
          }).value('under'),
        ),
        _refusal(
          '`under` is not limited to the fields its decoder reads (1 more)',
        ),
      );
    });
  });

  test('a refusal names a list element by its position', () {
    final to = JsonValue.decode(
      jsonEncode({
        'to': ['https://a.example', 'not a site'],
      }),
    ).asObject().value('to').asList();
    expect(
      () => to.map(decodeOrigin).toList(),
      _refusal('`to[1]` is not an origin'),
    );
  });

  group('a refused value is never repeated in the error', () {
    const secret = 'tempauth=SECRET';
    final cases = <String, (Object? Function(), String)>{
      'origin with a query': (
        () => decodeOrigin(
          _object({'origin': 'https://a.example/download?$secret'})
              .value('origin'),
        ),
        '`origin` is not an origin',
      ),
      'origin with a port too big to read': (
        () => decodeOrigin(
          _object({'origin': 'https://secret.example:99999999999999999999'})
              .value('origin'),
        ),
        '`origin` is not an origin',
      ),
      'web path climbing out': (
        () => decodeWebPath(
          _object({'path': '/../download?$secret'}).value('path'),
        ),
        '`path` is not a web path',
      ),
      'path prefix with no trailing slash': (
        () => decodePathPrefix(_object({'p': '/download?$secret'}).value('p')),
        '`p` is not a path prefix',
      ),
      'origin inside an address prefix': (
        () => decodeAddressPrefix(
          _object({
            'under': {
              'origin': 'https://a.example/download?$secret',
              'pathPrefix': '/a/',
            },
          }).value('under'),
        ),
        '`under.origin` is not an origin',
      ),
      'a value read from a plain map': (
        () => decodeAddressPrefix(
          JsonValue.parse({
            'origin': 'https://a.example/download?$secret',
            'pathPrefix': '/a/',
          }),
        ),
        '`origin` is not an origin',
      ),
    };
    for (final MapEntry(key: name, value: (decode, message)) in cases.entries) {
      test(name, () => expect(decode, _refusal(message)));
    }
  });

  group('whatever is thrown below a decoder leaves as a refusal', () {
    const secret = 'tempauth=SECRET';
    final failures = <String, Never Function()>{
      'a FormatException with a source': () =>
          throw const FormatException(secret, secret, 0),
      'another Exception': () => throw _OtherException(secret),
      'an ArgumentError naming the value': () =>
          throw ArgumentError.value(secret),
      'a StateError': () => throw StateError(secret),
      'an Error with a stack trace that names the value': () =>
          Error.throwWithStackTrace(
            StateError(secret),
            StackTrace.fromString(secret),
          ),
    };
    for (final MapEntry(key: name, value: fail) in failures.entries) {
      test('$name, from a read', () {
        final (refusal, stackTrace) = _refusalOf(
          () => readOrRefuse(
            _object({'under': 1}).value('under'),
            DecodedValueKind.addressPrefix,
            fail,
          ),
        );
        expect(refusal.message, '`under` is not an address prefix');
        expect(refusal.source, isNull);
        expect('$refusal', isNot(contains('SECRET')));
        expect('$stackTrace', isNot(contains('SECRET')));
      });

      test('$name, from a parser', () {
        final (refusal, stackTrace) = _refusalOf(
          () => parsedOrRefuse<Object>(
            _object({'under': 'x'}).value('under'),
            (_) => fail(),
            DecodedValueKind.addressPrefix,
          ),
        );
        expect(refusal.message, '`under` is not an address prefix');
        expect('$refusal', isNot(contains('SECRET')));
        expect('$stackTrace', isNot(contains('SECRET')));
      });
    }
  });
}
