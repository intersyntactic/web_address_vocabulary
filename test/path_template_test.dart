import 'dart:math';

import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

const _graphWrite =
    '/me/drive/root:/Reports/{name}.docx:/content'
    '?%40microsoft.graph.conflictBehavior=fail';

/// Whether [unit] alone is refused for what it is, as opposed to for the
/// text around it.
bool _refusedAlone(int unit) =>
    unit <= 0x1f ||
    (unit >= 0x7f && unit <= 0x9f) ||
    (unit >= 0xd800 && unit <= 0xdfff) ||
    unit == 0xfeff ||
    unit == 0x2e ||
    unit == 0x2f ||
    unit == 0x5c ||
    unit == 0x3a ||
    const {
      0x2024, 0x2025, 0x2026, 0xfe52, 0xff0e, 0x2215, 0x2044, 0xff0f, //
      0xfe68, 0xff3c, 0xfe55, 0xff1a, 0x2236,
    }.contains(unit);

/// [segment]'s properties that make it one segment whatever it holds.
void _expectOneSegment(PathSegment segment) {
  expect(segment.encoded, isNot(contains('/')));
  final path = WebPath.parse('/${segment.encoded}');
  expect(path, isNotNull, reason: segment.encoded);
  final uri = Uri.parse('https://origin.invalid${path!.value}');
  expect(uri.pathSegments, [segment.text], reason: segment.encoded);
}

void main() {
  group('PathSegment.parse', () {
    test('accepts ordinary names, kept as written', () {
      for (final name in [
        'Report.docx',
        'résumé 2026.docx',
        '50% done.docx',
        'a=b&c?d#e@f.docx',
        "it's (final)!.docx",
        '😀.docx',
        '.hidden',
        'x.',
      ]) {
        final segment = PathSegment.parse(name);
        expect(segment?.text, name);
        _expectOneSegment(segment!);
      }
    });

    test('refuses what could leave, split or reshape the segment', () {
      for (final name in [
        '',
        '.',
        '..',
        '...',
        'a/b',
        r'a\b',
        'a:b',
        'v1..2',
        '..a',
        '%2e',
        '%2E%2E',
        '%2f',
        '%5C',
        '%25',
        'a\x00b',
        '\x1f',
        '\x7f',
        '\x80',
        '\x9f',
        '\ud800',
        'a\udc00',
        '\ud800a',
        '\udc00\ud800',
        '\ufeff',
        'a\ufeffb',
        '\uff0e\uff0e',
        '\u2025',
        'a\uff0fb',
        'a\uff1ab',
        'a\uff3cb',
        'a\u2215b',
      ]) {
        expect(
          PathSegment.parse(name),
          isNull,
          reason: name.codeUnits.join(','),
        );
      }
    });

    test('refuses a name longer than mostCodeUnits, counting code units', () {
      final pair = '😀';
      expect(pair.length, 2);
      final atCap = pair * (PathSegment.mostCodeUnits ~/ 2);
      expect(PathSegment.parse(atCap), isNotNull);
      expect(PathSegment.parse('$atCap😀'), isNull);
    });

    test('decides every single code unit by what it is', () {
      for (var unit = 0; unit <= 0xffff; unit++) {
        final segment = PathSegment.parse(String.fromCharCode(unit));
        expect(segment == null, _refusedAlone(unit), reason: '$unit');
        if (segment != null) _expectOneSegment(segment);
      }
    });

    test('anything it accepts is exactly one segment', () {
      final random = Random(17);
      const alphabet = [
        'a',
        '.',
        '%',
        '2',
        'e',
        'f',
        '5',
        'c',
        'E',
        'F',
        'C',
        '/',
        r'\',
        ':',
        '?',
        '#',
        '@',
        '=',
        '&',
        ' ',
        '~',
        '!',
        "'",
        '(',
        ')',
        '*',
        '+',
        ',',
        ';',
        '[',
        ']',
        '{',
        '}',
        'é',
        '\u0130',
        '\u212A',
        '\u00A0',
        '\u200E',
        '😀',
        '\ud800',
        '\x00',
        '\x85',
      ];
      var accepted = 0;
      for (var i = 0; i < 20000; i++) {
        final name = [
          for (var k = random.nextInt(8) + 1; k > 0; k--)
            alphabet[random.nextInt(alphabet.length)],
        ].join();
        final segment = PathSegment.parse(name);
        if (segment == null) continue;
        accepted++;
        expect(segment.text, name);
        _expectOneSegment(segment);
      }
      expect(accepted, greaterThan(1000));
    });
  });

  group('PathTemplate.parse', () {
    test('accepts holes with fixed text beside them and a fixed query', () {
      final template = PathTemplate.parse(_graphWrite);
      expect(template?.holes, {'name'});
      expect(PathTemplate.parse('/drives/{drive}/items/{item}')?.holes, {
        'drive',
        'item',
      });
      expect(PathTemplate.parse('/no/holes')?.holes, isEmpty);
    });

    test('refuses malformed holes and what is not a web path', () {
      for (final raw in [
        'a/{name}',
        '',
        '/{name',
        '/name}',
        '/}name{',
        '/{}',
        '/{1a}',
        '/{a-b}',
        '/{a}{b}',
        '/{a}x{b}',
        '/{a}/{a}',
        '/x?q={name}',
        '/../{name}',
        '/@x/{name}',
        '/a/%2{name}',
        '/a/%{name}',
        '//{name}',
        '/{name}#x',
      ]) {
        expect(PathTemplate.parse(raw), isNull, reason: raw);
      }
    });
  });

  group('PathTemplate.fill', () {
    final template = PathTemplate.parse(_graphWrite)!;

    test('puts each fill in as one escaped segment and keeps the query', () {
      final path = template.fill({'name': PathSegment.parse('Q3 plan')!});
      expect(
        path?.value,
        '/me/drive/root:/Reports/Q3%20plan.docx:/content'
        '?%40microsoft.graph.conflictBehavior=fail',
      );
    });

    test('refuses fills that are not exactly the holes', () {
      final x = PathSegment.parse('x')!;
      expect(template.fill({}), isNull);
      expect(template.fill({'other': x}), isNull);
      expect(template.fill({'name': x, 'other': x}), isNull);
    });

    test('refuses a fill the fixed text beside it makes unsafe', () {
      expect(template.fill({'name': PathSegment.parse('a.')!}), isNull);
    });
  });

  group('PathTemplate.matchPath', () {
    final template = PathTemplate.parse(_graphWrite)!;

    test('gives back the fill, ignoring the query', () {
      for (final query in ['', '?x=1', '?%40microsoft.graph.a=b']) {
        final path = WebPath.parse(
          '/me/drive/root:/Reports/Q3%20plan.docx:/content$query',
        )!;
        expect(template.matchPath(path), {
          'name': PathSegment.parse('Q3 plan'),
        });
      }
    });

    test('refuses every spelling of a name but its own', () {
      for (final raw in [
        '/me/drive/root:/Reports/x%21.docx:/content',
        '/me/drive/root:/Reports/a=b.docx:/content',
        '/me/drive/root:/Reports/%3A.docx:/content',
        '/me/drive/root:/Reports/%2F.docx:/content',
        '/me/drive/root:/Reports/%5C.docx:/content',
        '/me/drive/root:/Reports/%FF.docx:/content',
      ]) {
        final path = WebPath.parse(raw);
        expect(path, isNotNull, reason: raw);
        expect(template.matchPath(path!), isNull, reason: raw);
      }
    });

    test('refuses other fixed text, other depths and an empty hole', () {
      for (final raw in [
        '/me/drive/root:/reports/x.docx:/content',
        '/me/drive/root:/Reports/x.docx%3A/content',
        '/me/drive/root:/Reports/x.doc:/content',
        '/me/drive/root:/Reports/a/x.docx:/content',
        '/me/drive/root:/Reports/.docx:/content',
        '/me/drive/root:/Reports/x.docx:/content/',
        '',
      ]) {
        expect(template.matchPath(WebPath.parse(raw)!), isNull, reason: raw);
      }
    });

    test('is the inverse of fill', () {
      final twoHoles = PathTemplate.parse('/d/{drive}/i/pre{item}post?k=v')!;
      final random = Random(23);
      const alphabet = [
        'a',
        '.',
        '%',
        '2',
        'e',
        ' ',
        '~',
        '!',
        '=',
        '@',
        '#',
        '?',
        'é',
        '😀',
        'p',
        'o',
        's',
        't',
      ];
      String name() => [
        for (var k = random.nextInt(6) + 1; k > 0; k--)
          alphabet[random.nextInt(alphabet.length)],
      ].join();
      var filled = 0;
      for (var i = 0; i < 5000; i++) {
        final drive = PathSegment.parse(name());
        final item = PathSegment.parse(name());
        if (drive == null || item == null) continue;
        final fills = {'drive': drive, 'item': item};
        final path = twoHoles.fill(fills);
        if (path == null) continue;
        filled++;
        expect(twoHoles.matchPath(path), fills);
        expect(twoHoles.fill(twoHoles.matchPath(path)!), path);
      }
      expect(filled, greaterThan(1000));
    });
  });

  group('wire', () {
    test('a segment round-trips as the name as written', () {
      final segment = PathSegment.parse('Q3 plan.docx')!;
      expect(encodePathSegment(segment), 'Q3 plan.docx');
      expect(
        decodePathSegment(JsonValue.parse(encodePathSegment(segment))),
        segment,
      );
    });

    test('a template round-trips', () {
      final template = PathTemplate.parse(_graphWrite)!;
      expect(
        decodePathTemplate(JsonValue.parse(encodePathTemplate(template))),
        template,
      );
    });

    test('refuses what parse refuses, naming only the phrase', () {
      expect(
        () => decodePathSegment(JsonValue.parse('..')),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.toString(),
            'message',
            allOf(contains('a path segment'), isNot(contains('..'))),
          ),
        ),
      );
      expect(
        () => decodePathTemplate(JsonValue.parse('/{a}{b}')),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.toString(),
            'message',
            allOf(contains('a path template'), isNot(contains('{a}'))),
          ),
        ),
      );
    });
  });
}
