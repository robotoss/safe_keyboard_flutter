// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Checks that the tests notice broken code.
///
/// Every mutant is the plugin with one small change. A mutant that passes the
/// tests has survived, so nothing checks the changed code. Mutants that do not
/// compile are not counted as caught.
///
/// Run from the package root. The working tree is never modified:
///
///     dart run tool/mutation_test.dart dart
///     dart run tool/mutation_test.dart android
///     dart run tool/mutation_test.dart ios SIMULATOR_UDID
///
/// Append `--only=TEXT` to run just the mutants with TEXT in their description,
/// or `--since=COMMIT` to run just the mutants of the lines changed since then.
Future<void> main(List<String> arguments) async {
  String? option(String prefix) => arguments
      .where((argument) => argument.startsWith(prefix))
      .map((argument) => argument.substring(prefix.length))
      .firstOrNull;
  final only = option('--only=');
  final since = option('--since=');
  final positional = arguments.where((a) => !a.startsWith('--')).toList();
  final suite = switch (positional) {
    ['dart'] => _Suite.dart(),
    ['android'] => _Suite.android(),
    ['ios', final udid] => _Suite.ios(udid),
    _ => null,
  };
  if (suite == null) {
    print('Usage: dart run tool/mutation_test.dart dart|android|ios UDID');
    exit(64);
  }

  final changed = since == null ? null : await _changedLines(since);
  final mutants = [for (final file in suite.files) ..._createMutants(file)]
      .where((mutant) => only == null || '$mutant'.contains(only))
      .where((m) => changed?.contains((m.path, m.line)) ?? true)
      .toList();
  print('${mutants.length} mutants');

  final queue = [...mutants];
  final results = <_Result, List<_Mutant>>{
    for (final result in _Result.values) result: [],
  };

  Future<void> work(int index) async {
    final temporary = Directory.systemTemp.createTempSync('mutation_$index');
    // Swift Package Manager expects the directory to be named as the package.
    final directory = Directory('${temporary.path}/safe_keyboard_flutter')
      ..createSync();
    try {
      await _copyPackage(directory);
      if (positional.first == 'ios') {
        // Generates the Swift packages that the Xcode project refers to.
        await _runFlutter([
          'build',
          'ios',
          '--simulator',
          '--config-only',
        ], '${directory.path}/example');
      }
      final baseline = await suite.run(directory.path);
      if (baseline != _Result.survived) {
        throw StateError('The tests fail without mutations: ${baseline.name}');
      }
      while (queue.isNotEmpty) {
        final mutant = queue.removeAt(0);
        final file = File('${directory.path}/${mutant.path}');
        final original = file.readAsStringSync();
        file.writeAsStringSync(mutant.apply(original));
        final result = await suite.run(directory.path);
        file.writeAsStringSync(original);
        results[result]!.add(mutant);
        print('${result.name.padRight(8)} $mutant');
      }
    } finally {
      temporary.deleteSync(recursive: true);
    }
  }

  await Future.wait([for (var i = 0; i < suite.workers; i++) work(i)]);

  print('');
  for (final MapEntry(:key, :value) in results.entries) {
    print('${key.name}: ${value.length}');
  }
  for (final mutant in results[_Result.survived]!) {
    print('  SURVIVED $mutant');
  }
  if (results[_Result.survived]!.isNotEmpty) exitCode = 1;
}

enum _Result { killed, timeout, invalid, survived }

class _Suite {
  _Suite.dart()
    : files = [
        'lib/src/safe_keyboard_editing_controller.dart',
        'lib/src/safe_keyboard_flutter.dart',
        'lib/src/secret/secret_buffer.dart',
        'lib/src/platform/ios_keyboard_platform.dart',
      ],
      workers = 4,
      command = ['flutter', 'test', '--no-pub'],
      directory = '',
      compileError = RegExp(r'Compilation failed|Error: '),
      timeout = const Duration(minutes: 1);

  _Suite.android()
    : files = [
        for (final name in [
          'SafeInputConnection',
          'SafeInputView',
          'SafeKeyboardBridge',
          'SafeKeyboardHost',
        ])
          'android/src/main/kotlin/com/robotoss/safe_keyboard_flutter/$name.kt',
      ],
      workers = 1,
      command = ['./gradlew', ':safe_keyboard_flutter:testDebugUnitTest'],
      directory = 'example/android',
      compileError = RegExp('compileDebugKotlin|^e: ', multiLine: true),
      timeout = const Duration(minutes: 5);

  _Suite.ios(String udid)
    : files = [
        for (final name in ['SafeInputView', 'SafeKeyboardFlutterPlugin'])
          'ios/safe_keyboard_flutter/Sources/safe_keyboard_flutter/$name.swift',
      ],
      workers = 1,
      command = [
        'xcodebuild',
        'test',
        '-workspace',
        'Runner.xcworkspace',
        '-scheme',
        'Runner',
        '-destination',
        'id=$udid',
        '-derivedDataPath',
        'build/dd',
        '-only-testing:RunnerTests',
        '-parallel-testing-enabled',
        'NO',
      ],
      directory = 'example/ios',
      compileError = RegExp(r'\.swift:\d+:\d+: error: (?!-\[)'),
      timeout = const Duration(minutes: 5);

  final List<String> files;
  final int workers;
  final List<String> command;
  final String directory;
  final RegExp compileError;
  final Duration timeout;

  Future<_Result> run(String root) async {
    final process = await Process.start(
      command.first,
      command.skip(1).toList(),
      workingDirectory: '$root/$directory',
    );
    var timedOut = false;
    final timer = Timer(timeout, () {
      timedOut = true;
      process.kill();
    });
    final output = StringBuffer();
    await Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(output.write),
    ]);
    final exitCode = await process.exitCode;
    timer.cancel();
    if (timedOut) return _Result.timeout;
    if (exitCode == 0) return _Result.survived;
    final isInvalid = compileError.hasMatch(
      // Gradle also mentions successful tasks.
      output.toString().replaceAll(RegExp('^> Task .*', multiLine: true), ''),
    );
    if (isInvalid) return _Result.invalid;
    return _Result.killed;
  }
}

class _Mutant {
  const _Mutant(this.path, this.line, this.before, this.after);

  final String path;
  final int line;
  final String before;
  final String after;

  String apply(String source) {
    final lines = source.split('\n');
    assert(lines[line] == before);
    lines[line] = after;
    return lines.join('\n');
  }

  @override
  String toString() {
    final result = after.trim().isEmpty ? '(removed)' : after.trim();
    return '${path.split('/').last}:${line + 1}: '
        '${before.trim()}  =>  $result';
  }
}

/// Replacements for the matches of each pattern.
final _operators = <(RegExp, List<String>)>[
  (RegExp(r' == '), [' != ']),
  (RegExp(r' != '), [' == ']),
  (RegExp(r' && '), [' || ']),
  (RegExp(r' \|\| '), [' && ']),
  (RegExp(r' > '), [' >= ', ' <= ']),
  (RegExp(r' < '), [' <= ', ' >= ']),
  (RegExp(r' \+ '), [' - ']),
  (RegExp(r' - '), [' + ']),
  (RegExp(r' \+= '), [' -= ']),
  (RegExp(r'\+\+'), ['--']),
  (RegExp(r' or '), [' and ']),
  (RegExp(r' and '), [' or ']),
  (RegExp(r'\btrue\b'), ['false']),
  (RegExp(r'\bfalse\b'), ['true']),
  (RegExp(r'\b0\b'), ['1']),
  (RegExp(r'\b1\b'), ['0', '2']),
  (RegExp(r'\bmaxOf\b'), ['minOf']),
  (RegExp(r'\bmax\('), ['min(']),
  (RegExp(r'(?<=[\s(])!(?=[\w(])'), ['']),
];

/// Lines and single mutants that behave exactly like the original.
const _equivalent = {
  // Any sequence of distinct identifiers works.
  'static int _nextFieldId = 0;',
  'final int _fieldId = _nextFieldId++;',
  // Every method that depends on this flag is overridden.
  'BaseInputConnection(view, false) {',
  // No accent is combined with anything until a dead key is pressed.
  'private var pendingAccent = 0',
  // Refreshes only the suggestions, which belong to iOS.
  'view.reloadInputViews()',
  // Differs only on Android 8.0. The tests run on a newer version.
  'if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return  =>  '
      'if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.O) return',
  // LengthLimitingTextInputFormatter does not accept zero.
  'if (maxLength != null && maxLength > 0) return maxLength;  =>  '
      'if (maxLength != null && maxLength >= 0) return maxLength;',
  // Any negative number differs from a real length.
  'if (_reportedLength != null) _reportedLength = -1;  =>  '
      'if (_reportedLength != null) _reportedLength = -2;',
  // Removing the view also takes its focus.
  'inputView?.resignFirstResponder()',
  // There is no accent with the code 1 either.
  'pendingAccent = 0  =>  pendingAccent = 1',
  // Without the view nothing reads the identifier.
  'activeFieldId = null',
  // Only lets the garbage collector free the view earlier.
  'previousFocus = null',
  // Matters only for a stylus, and only on iPad.
  'bool get scribbleInProgress => false;',
  // Nothing has to be moved or wiped if the length stays the same.
  'if (shift > 0) {  =>  if (shift >= 0) {',
  'if (newLength < _length) _encrypted.fillRange(newLength, _length, 0);  =>  '
      'if (newLength <= _length) _encrypted.fillRange(newLength, _length, 0);',
  // The memory is already wiped. This only frees it earlier.
  '_finalizer.detach(this);',
  // No character takes zero bytes.
  'static const _utf8Markers = [0, 0x00, 0xC0, 0xE0, 0xF0];  =>  '
      'static const _utf8Markers = [1, 0x00, 0xC0, 0xE0, 0xF0];',
  // Zero is handled one line above.
  'return distance > 0 ? .orderedAscending : .orderedDescending  =>  '
      'return distance >= 0 ? .orderedAscending : .orderedDescending',
  // Only a hint for developers.
  'NSLog("SafeKeyboard: no view controller is attached")',
};

/// A line that is a whole statement: a call, an assignment or a return.
final _statement = RegExp(
  r'^\s*(?!return\b|val |var |let |final |const |import |super\.|private |}|'
  r'override |@|static |fun |func )'
  r'[\w_$!?.()\[\]]+(\(.*\)| = .+|\+\+)( \})?;?$',
);

Iterable<_Mutant> _createMutants(String path) sync* {
  final lines = File(path).readAsLinesSync();
  for (final (index, line) in lines.indexed) {
    final code = line.trimLeft();
    if (code.startsWith(RegExp(r'''['"]|//|/?\*|import |@|assert\('''))) {
      continue;
    }
    if (_equivalent.contains(code)) continue;

    if (_statement.hasMatch(line)) yield _Mutant(path, index, line, '');
    for (final (pattern, replacements) in _operators) {
      for (final match in pattern.allMatches(line)) {
        for (final replacement in replacements) {
          final after = line.replaceRange(match.start, match.end, replacement);
          if (_equivalent.contains('$code  =>  ${after.trim()}')) continue;
          yield _Mutant(path, index, line, after);
        }
      }
    }
  }
}

/// The files and zero-based numbers of the lines changed since [commit].
Future<Set<(String, int)>> _changedLines(String commit) async {
  final result = await Process.run('git', ['diff', '-U0', commit]);
  if (result.exitCode != 0) throw StateError('${result.stderr}');
  final lines = <(String, int)>{};
  var path = '';
  for (final line in LineSplitter.split('${result.stdout}')) {
    if (line.startsWith('+++ b/')) path = line.substring('+++ b/'.length);
    final hunk = RegExp(r'^@@ .* \+(\d+)(?:,(\d+))? @@').firstMatch(line);
    if (hunk == null) continue;
    final start = int.parse(hunk[1]!) - 1;
    final count = int.parse(hunk[2] ?? '1');
    for (var i = 0; i < count; i++) {
      lines.add((path, start + i));
    }
  }
  return lines;
}

/// Copies the package without build outputs.
Future<void> _copyPackage(Directory target) async {
  final result = await Process.run('rsync', [
    '-a',
    for (final name in ['.git', 'build', '.gradle', '.idea', 'ephemeral'])
      '--exclude=$name',
    './',
    target.path,
  ]);
  if (result.exitCode != 0) throw StateError('${result.stderr}');
  await _runFlutter(['pub', 'get'], target.path);
}

Future<void> _runFlutter(List<String> arguments, String directory) async {
  final result = await Process.run(
    'flutter',
    arguments,
    workingDirectory: directory,
  );
  if (result.exitCode != 0) {
    throw StateError('${result.stdout}${result.stderr}');
  }
}
