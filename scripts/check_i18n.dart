// Run from the repo root: dart run scripts/check_i18n.dart
// Checks: (1) bn/en ARB key parity, (2) placeholder parity, (3) empty values,
// (4) likely hardcoded UI strings in lib/ (Text('...'), labelText: '...', etc.).
import 'dart:convert';
import 'dart:io';

const bnPath = 'lib/l10n/app_bn.arb';
const enPath = 'lib/l10n/app_en.arb';

Map<String, dynamic> load(String path) {
  final f = File(path);
  if (!f.existsSync()) {
    stderr.writeln('Missing file: $path');
    exit(2);
  }
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

Set<String> keysOf(Map<String, dynamic> m) =>
    m.keys.where((k) => !k.startsWith('@')).toSet();

Set<String> placeholders(String s) =>
    RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toSet();

void main() {
  final bn = load(bnPath);
  final en = load(enPath);
  var problems = 0;

  final kb = keysOf(bn), ke = keysOf(en);
  final missingInEn = kb.difference(ke).toList()..sort();
  final missingInBn = ke.difference(kb).toList()..sort();
  if (missingInEn.isNotEmpty) {
    problems += missingInEn.length;
    stderr.writeln('Missing in en: $missingInEn');
  }
  if (missingInBn.isNotEmpty) {
    problems += missingInBn.length;
    stderr.writeln('Missing in bn: $missingInBn');
  }

  for (final k in kb.intersection(ke)) {
    final b = bn[k] as String, e = en[k] as String;
    if (b.trim().isEmpty || e.trim().isEmpty) {
      problems++;
      stderr.writeln('Empty value for key: $k');
    }
    if (placeholders(b).difference(placeholders(e)).isNotEmpty ||
        placeholders(e).difference(placeholders(b)).isNotEmpty) {
      problems++;
      stderr.writeln('Placeholder mismatch for key: $k');
    }
  }

  // Heuristic scan for hardcoded user-visible strings.
  final patterns = <RegExp>[
    RegExp(r"""Text\(\s*(['"])(?!\s*\1)(.+?)\1"""),
    RegExp(r"""(labelText|hintText|helperText|title|tooltip|semanticsLabel)\s*:\s*(const\s+)?(Text\()?\s*(['"])(?!\s*\4)(.+?)\4"""),
  ];
  final dir = Directory('lib');
  if (dir.existsSync()) {
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      if (f.path.contains('lib/l10n/') ||
          f.path.endsWith('.g.dart') ||
          f.path.endsWith('.freezed.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.contains('// i18n-ignore')) continue;
        for (final p in patterns) {
          if (p.hasMatch(line)) {
            problems++;
            stderr.writeln('Hardcoded string? ${f.path}:${i + 1}: ${line.trim()}');
            break;
          }
        }
      }
    }
  }

  if (problems == 0) {
    stdout.writeln('i18n OK: ${kb.length} keys in bn and en.');
  } else {
    stderr.writeln('i18n check failed with $problems problem(s).');
    exit(1);
  }
}
