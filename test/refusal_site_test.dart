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
    if (node.name == 'FormatException') _record(node);
    super.visitSimpleIdentifier(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'FormatException') {
      _record(node);
    }
    super.visitInstanceCreationExpression(node);
  }
}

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
      final literal = switch (arguments) {
        [_, SimpleStringLiteral()] => true,
        [_, AdjacentStrings(:final strings)] => strings.every(
          (s) => s is SimpleStringLiteral,
        ),
        _ => false,
      };
      if (!literal) found.add(node.toSource());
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
      '''),
      ['<outside a function>', 'p', 'q'],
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
        r'${raw.length}',
      ]),
    );
  });

  test('wire.dart puts no value into a refusal message', () {
    expect(
      leakyMessageParts(File('lib/src/wire.dart').readAsStringSync()),
      isEmpty,
      reason: 'a message holds only the field path and a literal description',
    );
  });
}
