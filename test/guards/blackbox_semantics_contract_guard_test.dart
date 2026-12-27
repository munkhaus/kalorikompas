// Generic Consumer App Factory CI Guard: Black-Box Maestro Semantics Contract.
// Uses pure-Dart package:test/test.dart for the 0-1s fast path.
import 'dart:io';

import 'package:test/test.dart';

void main() {
  final repoRoot = Directory.current;
  final flowsDir = Directory('${repoRoot.path}/maestro/flows');
  final libDir = Directory('${repoRoot.path}/lib');

  String? resolveExpectedAppId() {
    final cfg = File('${repoRoot.path}/app_factory.yaml');
    if (!cfg.existsSync()) return null;
    final text = cfg.readAsStringSync();
    for (final key in ['android_package', 'bundle_id', 'application_id', 'app_id']) {
      final m = RegExp(
        '^\\s*$key\\s*:\\s*[\'"]?([A-Za-z0-9._-]+)[\'"]?',
        multiLine: true,
      ).firstMatch(text);
      if (m != null) return m.group(1);
    }
    return null;
  }

  Set<RegExp> collectDeclaredIdentifierPatterns() {
    final patterns = <RegExp>{};
    if (!libDir.existsSync()) return patterns;
    final declRegex = RegExp(
      r'''(?:identifier|semanticsIdentifier)\s*:\s*['"]([^'"]+)['"]''',
    );
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final content = entity.readAsStringSync();
      for (final match in declRegex.allMatches(content)) {
        final raw = match.group(1)!;
        final escaped = raw
            .split(RegExp(r'\$\{[^}]+\}|\$[A-Za-z_][A-Za-z0-9_]*'))
            .map(RegExp.escape)
            .join(r'[A-Za-z0-9_]+');
        patterns.add(RegExp('^$escaped\$'));
      }
    }
    return patterns;
  }

  group('Black-box Maestro Semantics contract guard', () {
    test('every Maestro flow has valid structure and matching appId', () {
      if (!flowsDir.existsSync()) return;
      final flowFiles = flowsDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.yaml') || f.path.endsWith('.yml'))
          .toList();
      if (flowFiles.isEmpty) return;

      final expectedAppId = resolveExpectedAppId();
      for (final file in flowFiles) {
        final content = file.readAsStringSync();
        expect(
          content,
          contains('\n---\n'),
          reason: '${file.path} must contain Maestro header/body separator ---',
        );
        if (expectedAppId != null) {
          expect(
            content,
            contains('appId: $expectedAppId'),
            reason: '${file.path} must target appId: $expectedAppId from app_factory.yaml',
          );
        }
      }
    });

    test('every Maestro id selector exists as a Semantics identifier in lib/', () {
      if (!flowsDir.existsSync()) return;
      final flowFiles = flowsDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.yaml') || f.path.endsWith('.yml'))
          .toList();
      if (flowFiles.isEmpty) return;

      final declared = collectDeclaredIdentifierPatterns();
      final idRegex = RegExp(r'''^\s*id:\s*["']([^"']+)["']''', multiLine: true);
      final missing = <String>[];

      for (final file in flowFiles) {
        final content = file.readAsStringSync();
        for (final match in idRegex.allMatches(content)) {
          final id = match.group(1)!;
          if (!declared.any((pattern) => pattern.hasMatch(id))) {
            missing.add('${file.uri.pathSegments.last}: id "$id"');
          }
        }
      }

      expect(
        missing,
        isEmpty,
        reason:
            'Every Maestro id selector must match a Semantics(identifier:) in lib/. '
            'Missing:\n${missing.join('\n')}',
      );
    });
  });
}
