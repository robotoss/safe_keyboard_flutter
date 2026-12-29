import 'dart:io';

import 'package:jnigen/jnigen.dart';

/// Regenerates the Android bindings.
///
/// Compile the Kotlin code first, then run `dart run tool/jnigen.dart`:
/// `cd example/android && ./gradlew :safe_keyboard_flutter:compileDebugKotlin`
Future<void> main() async {
  final root = Platform.script.resolve('../');
  const package = 'com.robotoss.safe_keyboard_flutter';

  await JniGenerator(
    input: Input(
      classPath: [
        root.resolve(
          'example/build/safe_keyboard_flutter/tmp/kotlin-classes/debug/',
        ),
      ],
      classes: ['$package.SafeKeyboardBridge', '$package.SafeKeyboardListener'],
      backend: SummarizerBackend.asm,
    ),
    output: Output(
      dart: DartOutput(
        path: root.resolve('lib/src/platform/android_bindings.g.dart'),
        structure: OutputStructure.singleFile,
      ),
    ),
  ).generate();
}
