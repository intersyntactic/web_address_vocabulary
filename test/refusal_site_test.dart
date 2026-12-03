import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:test/test.dart';

/// The names of the declarations in [source] that build or tear off a
/// `FormatException`, one entry per site.
///
/// Read from the unresolved parse tree, so a comment or a string can't
/// count. A call (prefixed or not) and a `FormatException.new` tear-off
/// hold the class name as an identifier; `new` and `const` name it as a
/// type. A `catch` clause's `on FormatException` builds nothing.
List<String> formatExceptionBuilders(String source) {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  final found = <String>[];
  unit.accept(_FormatExceptionFinder(found));
  return found;
}

final class _FormatExceptionFinder extends RecursiveAstVisitor<void> {
  _FormatExceptionFinder(this.found);

  final List<String> found;

  void _record(AstNode node) =>
      found.add(switch (node.thisOrAncestorOfType<FunctionDeclaration>()) {
        final FunctionDeclaration f => f.name.lexeme,
        null => '<outside a function>',
      });

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    // A constructor's own name and a `[Name]` doc reference build nothing.
    final declares = switch (node.parent) {
      ConstructorDeclaration(:final typeName) => typeName == node,
      CommentReference() => true,
      _ => false,
    };
    if (_built.contains(node.name) && !declares) _record(node);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_built.contains(node.constructorName.type.name.lexeme)) {
      _record(node);
    }
    super.visitInstanceCreationExpression(node);
  }
}

/// The exception classes whose construction is counted: the SDK's, and the
/// private subclass `_refused` builds.
const _built = {'FormatException', '_Refusal'};

/// The public `decode*` functions in [source] whose body is not exactly
/// `_readAt(field, ...)`, the one boundary that keeps an exception from
/// below this package from leaving a decoder with its input.
///
/// Also every decoder it examined, so a scan that found none can't pass.
({List<String> examined, List<String> outside}) decodersOutsideTheBoundary(
  String source,
) {
  final decoders = [
    for (final declaration in parseString(
      content: source,
      throwIfDiagnostics: false,
    ).unit.declarations.whereType<FunctionDeclaration>())
      if (declaration.name.lexeme.startsWith('decode')) declaration,
  ];
  return (
    examined: [for (final d in decoders) d.name.lexeme],
    outside: [
      for (final d in decoders)
        if (!_isReadAtField(d.functionExpression.body)) d.name.lexeme,
    ],
  );
}

bool _isReadAtField(FunctionBody body) => switch (body) {
  ExpressionFunctionBody(
    expression: MethodInvocation(
      target: null,
      methodName: SimpleIdentifier(name: '_readAt'),
      argumentList: ArgumentList(
        arguments: [SimpleIdentifier(name: 'field'), FunctionExpression()],
      ),
    ),
  ) =>
    true,
  _ => false,
};

/// Every way [source] could put a value into a refusal's message, as its
/// source text: an interpolation of anything but `field` (inside
/// `_refused`, `field` or `what`), and a `_refused` call whose description
/// is not a plain literal.
List<String> leakyMessageParts(String source) {
  final found = <String>[];
  parseString(
    content: source,
    throwIfDiagnostics: false,
  ).unit.accept(_LeakyParts(found));
  return found;
}

final class _LeakyParts extends RecursiveAstVisitor<void> {
  _LeakyParts(this.found);

  final List<String> found;

  @override
  void visitInterpolationExpression(InterpolationExpression node) {
    final inRefused =
        node.thisOrAncestorOfType<FunctionDeclaration>()?.name.lexeme ==
        '_refused';
    final allowed = inRefused ? const {'field', 'what'} : const {'field'};
    final expression = node.expression;
    if (expression is! SimpleIdentifier || !allowed.contains(expression.name)) {
      found.add(node.toSource());
    }
    super.visitInterpolationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == '_refused') {
      final arguments = node.argumentList.arguments;
      // The field is `field` itself, or a string whose interpolations the
      // visitor above already holds to `field`.
      final fieldIsField = switch (arguments) {
        [SimpleIdentifier(name: 'field'), _] => true,
        [StringLiteral(), _] => true,
        _ => false,
      };
      final literal = switch (arguments) {
        [_, SimpleStringLiteral()] => true,
        [_, AdjacentStrings(:final strings)] => strings.every(
          (s) => s is SimpleStringLiteral,
        ),
        _ => false,
      };
      if (!fieldIsField || !literal) found.add(node.toSource());
    }
    super.visitMethodInvocation(node);
  }
}

void main() {
  test(
    'wire.dart builds every refusal in _refused, which never sees a value',
    () {
      final source = File('lib/src/wire.dart').readAsStringSync();
      expect(formatExceptionBuilders(source), ['_refused']);
    },
  );

  test('the finder counts both ways of writing a construction', () {
    expect(
      formatExceptionBuilders('''
        f() => FormatException('a');
        g() => new FormatException('b');
        h() => const FormatException('c');
        var top = FormatException('d');
      '''),
      ['f', 'g', 'h', '<outside a function>'],
    );
  });

  test('the finder counts a tear-off and a prefixed call', () {
    expect(
      formatExceptionBuilders('''
        import 'dart:core' as core;
        final t = FormatException.new;
        p() => core.FormatException('e');
        q() => const core.FormatException('f');
        // FormatException( in a comment
        final s = 'FormatException(';
        r() {
          try {} on FormatException {}
        }
        /// Not a [FormatException] site, nor a [_Refusal] one.
        final class _Refusal extends FormatException {
          const _Refusal(super.message);
        }
        u() => _Refusal('g');
      '''),
      ['<outside a function>', 'p', 'q', 'u'],
    );
  });

  test('every way a value could reach a message is found', () {
    expect(
      leakyMessageParts(r'''
        FormatException _refused(String field, String what) =>
            FormatException('$field: $what');
        void ok(String field) {
          _refused('$field.origin', 'plain');
          _refused(field, 'two ' 'parts');
        }
        void bad(String field, String raw, String what) {
          _refused(field, 'not $raw');
          _refused(field, what);
          _refused('$raw', 'plain');
          _refused(field, 'a ' 'b $raw');
          _refused(raw, 'plain');
          final s = 'echo ${raw.length}';
        }
      '''),
      unorderedEquals([
        r'$raw',
        "_refused(field, 'not \$raw')",
        '_refused(field, what)',
        r'$raw',
        r'$raw',
        "_refused(field, 'a ' 'b \$raw')",
        "_refused(raw, 'plain')",
        r'${raw.length}',
      ]),
    );
  });

  test('a decoder outside the boundary is found', () {
    final (:examined, :outside) = decodersOutsideTheBoundary('''
        Origin decodeA(Object? json, [String field = 'a']) =>
            _readAt(field, () => parse(json));
        Origin decodeB(Object? json, [String field = 'b']) => parse(json);
        Origin decodeC(Object? json, [String field = 'c']) {
          return _readAt(field, () => parse(json));
        }
        Origin decodeD(Object? json, [String field = 'd']) =>
            _readAt('d', () => parse(json));
        Origin decodeE(Object? json, [String field = 'e']) =>
            other._readAt(field, () => parse(json));
        Object? encodeA(Origin o) => o;
      ''');
    expect(examined, ['decodeA', 'decodeB', 'decodeC', 'decodeD', 'decodeE']);
    expect(outside, ['decodeB', 'decodeC', 'decodeD', 'decodeE']);
  });

  test('every decoder in wire.dart reads through _readAt', () {
    final (:examined, :outside) = decodersOutsideTheBoundary(
      File('lib/src/wire.dart').readAsStringSync(),
    );
    expect(examined, [
      'decodeOrigin',
      'decodeWebPath',
      'decodePathPrefix',
      'decodeAddressPrefix',
    ]);
    expect(outside, isEmpty);
  });

  test('wire.dart puts no value into a refusal message', () {
    expect(
      leakyMessageParts(File('lib/src/wire.dart').readAsStringSync()),
      isEmpty,
      reason: 'a message holds only the field path and a literal description',
    );
  });
}
