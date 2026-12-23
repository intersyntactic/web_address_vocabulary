import 'dart:math';

import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:test/test.dart';

const _graphWrite =
    '/me/drive/root:/Reports/{name}.docx:/content'
    '?%40microsoft.graph.conflictBehavior=fail';

/// Every code point whose NFKC or NFKD form differs from it and holds `/`,
/// `\`, `:`, `.`, `%`, `?` or `#`, as of Unicode 16.0.
const _foldsToStructure = [
  0x2024,
  0x2025,
  0x2026,
  0x2047,
  0x2048,
  0x2049,
  0x2100,
  0x2101,
  0x2105,
  0x2106,
  0x2488,
  0x2489,
  0x248A,
  0x248B,
  0x248C,
  0x248D,
  0x248E,
  0x248F,
  0x2490,
  0x2491,
  0x2492,
  0x2493,
  0x2494,
  0x2495,
  0x2496,
  0x2497,
  0x2498,
  0x2499,
  0x249A,
  0x249B,
  0x2A74,
  0x33C2,
  0x33C7,
  0x33D8,
  0xFE13,
  0xFE16,
  0xFE19,
  0xFE30,
  0xFE52,
  0xFE55,
  0xFE56,
  0xFE5F,
  0xFE68,
  0xFE6A,
  0xFF03,
  0xFF05,
  0xFF0E,
  0xFF0F,
  0xFF1A,
  0xFF1F,
  0xFF3C,
  0x1F100,
];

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
        'a=b&c@f.docx',
        "it's (final)!.docx",
        '\u65E5\u672C.docx',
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
        ' ',
        '\u00A0',
        '\u3000',
        '. .',
        ' .',
        '.\u0301',
        'a%3Ab',
        'a%3ab',
        '%41',
        'x%3F',
        'a?b.docx',
        'a#b.docx',
        '?',
        '#',
        'x%23',
        '%\uFF12\uFF45',
        'a%2\uFF46b',
        '%\u0301',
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
      final pair = '\u{20000}';
      expect(pair.length, 2);
      final atCap = pair * (PathSegment.mostCodeUnits ~/ 2);
      expect(PathSegment.parse(atCap), isNotNull);
      expect(PathSegment.parse('$atCap$pair'), isNull);
    });

    test('refuses every character NFKC folds to structure', () {
      for (final codePoint in _foldsToStructure) {
        final character = String.fromCharCode(codePoint);
        expect(
          PathSegment.parse('a${character}b'),
          isNull,
          reason: '$codePoint',
        );
      }
    });

    test('accepts letters, quotes, dashes and currency; refuses symbols', () {
      for (final name in [
        'Nick\u2019s report',
        '50%.docx',
        '100% done',
        '%',
        'a%_b',
        '\u0645\u06CC\u200C\u062E\u0648\u0627\u0647\u0645',
        'caf\u00E9',
        'a \u2013 b',
        '\u201Cq\u201D',
        '\u20AC5',
        '\u65E5\u672C',
        '\u{20000}',
      ]) {
        expect(PathSegment.parse(name)?.text, name);
      }
      for (final name in [
        '\u{1F600}',
        '\u00A9',
        '\u2122',
        '\u00BD',
        '\u00B2',
        '\u2215',
        '\u2044',
        '\u2236',
        '\u00A7',
        '\u200E',
      ]) {
        expect(
          PathSegment.parse('a${name}b'),
          isNull,
          reason: name.runes.toString(),
        );
      }
    });

    test('every single code point it accepts is exactly one segment', () {
      var accepted = 0;
      for (var codePoint = 0; codePoint <= 0x10FFFF; codePoint++) {
        if (codePoint >= 0xD800 && codePoint <= 0xDFFF) continue;
        final segment = PathSegment.parse(String.fromCharCode(codePoint));
        if (segment == null) continue;
        accepted++;
        _expectOneSegment(segment);
      }
      expect(accepted, greaterThan(100000));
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
        '/me/drive/root:/Reports/a%3Fb.docx:/content',
        '/me/drive/root:/Reports/a%23b.docx:/content',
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
        ';',
        '[',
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
