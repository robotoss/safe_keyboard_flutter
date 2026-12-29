import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_keyboard_flutter/src/platform/ios_keyboard_platform.dart';
import 'package:safe_keyboard_flutter/src/platform/keyboard_platform.dart';

class _RecordingClient implements KeyboardClient {
  final List<String> events = [];

  @override
  void insertText(String text) => events.add('insert $text');

  @override
  void deleteBackward() => events.add('delete');

  @override
  void deleteCodePoints(int count) => events.add('deleteCodePoints $count');

  @override
  void submit() => events.add('submit');
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('safe_keyboard_flutter');

  late List<(String, Object?)> calls;
  late IosKeyboardPlatform platform;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add((call.method, call.arguments));
      return null;
    });
    platform = IosKeyboardPlatform();
  });

  Future<ByteData?> send(String method, [Map<String, Object>? arguments]) =>
      messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(method, arguments)),
        null,
      );

  test('maps the calls to channel messages', () async {
    platform
      ..show(1, 5, _RecordingClient())
      ..updateTextLength(1, 6)
      ..hide(1)
      ..release(1)
      ..release(2);
    await pumpEventQueue();

    expect(calls.map((call) => call.$1), [
      'reset',
      'show',
      'updateTextLength',
      'hide',
      'hide',
    ]);
    expect(calls[1].$2, {'fieldId': 1, 'textLength': 5});
    expect(calls[2].$2, {'fieldId': 1, 'textLength': 6});
    expect(calls[3].$2, {'fieldId': 1});
    expect(calls[4].$2, {'fieldId': 1});
  });

  test('delivers the events to the client of the field', () async {
    final first = _RecordingClient();
    final second = _RecordingClient();
    platform
      ..show(1, 0, first)
      ..show(2, 0, second);

    await send('insertText', {'fieldId': 1, 'text': 'я'});
    await send('deleteBackward', {'fieldId': 1});
    await send('submit', {'fieldId': 1});

    expect(first.events, ['insert я', 'delete', 'submit']);
    expect(second.events, isEmpty);
  });

  test('drops the events of a released field', () async {
    final client = _RecordingClient();
    platform
      ..show(1, 0, client)
      ..release(1);

    await send('insertText', {'fieldId': 1, 'text': 'a'});

    expect(client.events, isEmpty);
  });

  test('reports unknown methods as not implemented', () async {
    expect(await send('unknown', {'fieldId': 1}), isNull);
  });
}
