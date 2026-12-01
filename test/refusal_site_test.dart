import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:test/test.dart';

/// The names of the declarations in [source] that build a
/// `FormatException`, one entry per construction.
///
/// Read from the unresolved parse tree, where `FormatException(...)` without
/// `new` is a method invocation and with `new` or `const` an instance
/// creation, so both are counted.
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
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target == null && node.methodName.name == 'FormatException') {
      _record(node);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (node.constructorName.type.name.lexeme == 'FormatException') {
      _record(node);
    }
    super.visitInstanceCreationExpression(node);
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
}
