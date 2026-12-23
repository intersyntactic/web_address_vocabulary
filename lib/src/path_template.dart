import 'percent_decoding.dart';
import 'web_address.dart';

/// A name, such as a file name the model chose, that is sent as exactly one
/// segment of a [WebPath]: it can't add a segment, climb out of one, or
/// carry a separator a server reads, such as Graph's `:`.
final class PathSegment {
  const PathSegment._(this.text, this.encoded);

  /// The most UTF-16 code units a name may have, as SharePoint and Windows
  /// count a name's length. It caps the name alone: text a [PathTemplate]
  /// fixes beside a hole, such as `.docx`, is not counted.
  static const mostCodeUnits = 255;

  /// [decoded], the name as written rather than as escaped, or null when it
  /// is empty, longer than [mostCodeUnits], only dots, holds `/`, `\` or
  /// `:` or a character a Unicode compatibility mapping turns into one of
  /// them or into dots, a C0 control, DEL or a C1 control (U+0080 to
  /// U+009F), U+FEFF, or a lone surrogate, or when its escaped form would
  /// be refused as a [WebPath]. That last covers `..` anywhere, and the
  /// text `%2e`, `%2f`, `%5c` or `%25`, whose escaped forms a server that
  /// decodes twice would read as structure. U+FEFF is refused because a
  /// decoder that drops a byte order mark, as Dart's `Uri.pathSegments`
  /// does, reads a name of only U+FEFF as an empty segment, which names the
  /// folder rather than a file in it.
  ///
  /// It guards structure only: a name a server refuses for other reasons,
  /// such as SharePoint's `"`, `*`, `<`, `>`, `?` or `|`, is escaped and
  /// sent, and the server refuses it.
  static PathSegment? parse(String decoded) {
    if (decoded.isEmpty || decoded.length > mostCodeUnits) return null;
    if (_onlyDots.hasMatch(decoded) || decoded.contains(_refusedCharacter)) {
      return null;
    }
    if (_hasLoneSurrogate(decoded)) return null;
    final encoded = Uri.encodeComponent(decoded);
    if (WebPath.parse('/$encoded') == null) return null;
    return PathSegment._(decoded, encoded);
  }

  static final _onlyDots = RegExp(r'^\.+$');

  static final _refusedCharacter = RegExp(
    // Dots, slashes, backslashes and colons in fullwidth, small and other
    // compatibility forms, which NFKC folds to ASCII.
    r'[/\\:\x00-\x1f\x7f-\x9f\uFEFF\u2024-\u2026\uFE52\uFF0E'
    r'\u2215\u2044\uFF0F\uFE68\uFF3C\uFE55\uFF1A\u2236]',
  );

  static bool _hasLoneSurrogate(String text) {
    final units = text.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final unit = units[i];
      if (unit >= 0xdc00 && unit <= 0xdfff) return true;
      if (unit >= 0xd800 && unit <= 0xdbff) {
        if (i + 1 >= units.length) return true;
        final next = units[i + 1];
        if (next < 0xdc00 || next > 0xdfff) return true;
        i++;
      }
    }
    return false;
  }

  /// The name as written.
  final String text;

  /// The name as sent, escaped by [Uri.encodeComponent]: the one spelling
  /// [PathTemplate.fill] writes and [PathTemplate.matchPath] accepts.
  final String encoded;

  @override
  bool operator ==(Object other) => other is PathSegment && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => text;
}

/// A [WebPath] with named holes, such as
/// `/me/drive/root:/Reports/{name}.docx:/content`, each filled by a
/// [PathSegment] as exactly one segment. Text around a hole, such as
/// `.docx`, is fixed by the template, never by the fill.
final class PathTemplate {
  const PathTemplate._(this.value, this._segments, this._query, this.holes);

  /// [raw] as a template, or null unless every `{` opens a hole named by an
  /// identifier and closed by `}`, no segment holds two holes, no name is
  /// used twice, no hole is in the query, and with each hole filled by `x`
  /// it is a [WebPath].
  static PathTemplate? parse(String raw) {
    final queryAt = raw.indexOf('?');
    final path = queryAt < 0 ? raw : raw.substring(0, queryAt);
    final query = queryAt < 0 ? null : raw.substring(queryAt + 1);
    if (query != null && (query.contains('{') || query.contains('}'))) {
      return null;
    }
    if (!path.startsWith('/')) return null;
    final segments = <_TemplateSegment>[];
    final holes = <String>{};
    final placeholderFill = StringBuffer();
    for (final segment in path.substring(1).split('/')) {
      final parsed = _TemplateSegment.parse(segment);
      if (parsed == null) return null;
      if (parsed case _Hole(:final name) when !holes.add(name)) return null;
      segments.add(parsed);
      placeholderFill
        ..write('/')
        ..write(switch (parsed) {
          _Fixed(:final text) => text,
          _Hole(:final before, :final after) => '${before}x$after',
        });
    }
    if (query != null) placeholderFill.write('?$query');
    if (WebPath.parse(placeholderFill.toString()) == null) return null;
    return PathTemplate._(raw, segments, query, Set.unmodifiable(holes));
  }

  final String value;
  final List<_TemplateSegment> _segments;
  final String? _query;

  /// The names of the template's holes.
  final Set<String> holes;

  /// This template with each hole replaced by its fill's
  /// [PathSegment.encoded], and the template's own query kept, or null
  /// unless [fills] names exactly the template's holes and the result is a
  /// [WebPath]. A fill that is a [PathSegment] can still be refused here,
  /// by the text fixed beside it: `a.` in a hole followed by `.docx` makes
  /// `a..docx`, which [WebPath.parse] refuses.
  WebPath? fill(Map<String, PathSegment> fills) {
    if (fills.length != holes.length || !holes.containsAll(fills.keys)) {
      return null;
    }
    final filled = StringBuffer();
    for (final segment in _segments) {
      filled
        ..write('/')
        ..write(switch (segment) {
          _Fixed(:final text) => text,
          _Hole(:final before, :final name, :final after) =>
            '$before${fills[name]!.encoded}$after',
        });
    }
    if (_query case final query?) filled.write('?$query');
    return WebPath.parse(filled.toString());
  }

  /// The fill of each hole that makes [path]'s path, or null when there is
  /// none. Its query is not looked at, so a match says nothing about it:
  /// a caller that cares checks the query itself. Fixed text is compared
  /// byte for byte, so `:` and `%3A` differ here though [PathPrefix] treats
  /// them as one, and a hole's text must be its [PathSegment]'s
  /// [PathSegment.encoded], so a name has one spelling:
  /// `fill(matchPath(p)!)` gives `p` back whenever `p`'s query is the
  /// template's.
  Map<String, PathSegment>? matchPath(WebPath path) {
    final queryAt = path.value.indexOf('?');
    final raw = queryAt < 0 ? path.value : path.value.substring(0, queryAt);
    if (!raw.startsWith('/')) return null;
    final segments = raw.substring(1).split('/');
    if (segments.length != _segments.length) return null;
    final fills = <String, PathSegment>{};
    for (var i = 0; i < segments.length; i++) {
      final segment = segments[i];
      switch (_segments[i]) {
        case _Fixed(:final text):
          if (segment != text) return null;
        case _Hole(:final before, :final name, :final after):
          if (segment.length <= before.length + after.length ||
              !segment.startsWith(before) ||
              !segment.endsWith(after)) {
            return null;
          }
          final middle = segment.substring(
            before.length,
            segment.length - after.length,
          );
          final decoded = percentDecoded(middle);
          if (decoded == null) return null;
          final fill = PathSegment.parse(decoded);
          if (fill == null || fill.encoded != middle) return null;
          fills[name] = fill;
      }
    }
    return fills;
  }

  @override
  bool operator ==(Object other) =>
      other is PathTemplate && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// One `/`-separated segment of a [PathTemplate]'s path.
sealed class _TemplateSegment {
  const _TemplateSegment();

  /// [segment] as fixed text or as a hole with fixed text either side, or
  /// null when its braces don't make exactly one well-formed hole or none.
  static _TemplateSegment? parse(String segment) {
    final open = segment.indexOf('{');
    final close = segment.indexOf('}');
    if (open < 0 && close < 0) return _Fixed(segment);
    if (open < 0 || close < open) return null;
    if (segment.indexOf('{', open + 1) >= 0 ||
        segment.indexOf('}', close + 1) >= 0) {
      return null;
    }
    final name = segment.substring(open + 1, close);
    if (!_identifier.hasMatch(name)) return null;
    return _Hole(
      segment.substring(0, open),
      name,
      segment.substring(close + 1),
    );
  }

  static final _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
}

final class _Fixed extends _TemplateSegment {
  const _Fixed(this.text);

  final String text;
}

final class _Hole extends _TemplateSegment {
  const _Hole(this.before, this.name, this.after);

  final String before;
  final String name;
  final String after;
}
