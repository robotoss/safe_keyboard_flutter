import 'package:flutter/services.dart';

import 'keyboard_platform.dart';

/// Talks to the iOS side over a method channel.
class IosKeyboardPlatform implements KeyboardPlatform {
  /// Drops the native state that a hot restart may have left behind.
  IosKeyboardPlatform() {
    _channel.setMethodCallHandler(_onMethodCall);
    _channel.invokeMethod<void>('reset');
  }

  static const _channel = MethodChannel('safe_keyboard_flutter');

  final Map<int, KeyboardClient> _clients = {};

  @override
  void show(int fieldId, int textLength, KeyboardClient client) {
    _clients[fieldId] = client;
    _invoke('show', fieldId, textLength);
  }

  @override
  void updateTextLength(int fieldId, int textLength) =>
      _invoke('updateTextLength', fieldId, textLength);

  @override
  void hide(int fieldId) => _invoke('hide', fieldId);

  @override
  void release(int fieldId) {
    if (_clients.remove(fieldId) != null) hide(fieldId);
  }

  void _invoke(String method, int fieldId, [int? textLength]) {
    _channel.invokeMethod<void>(method, <String, int>{
      'fieldId': fieldId,
      'textLength': ?textLength,
    });
  }

  Future<void> _onMethodCall(MethodCall call) async {
    final arguments = call.arguments as Map<Object?, Object?>;
    final client = _clients[arguments['fieldId']];
    switch (call.method) {
      case 'insertText':
        client?.insertText(arguments['text']! as String);
      case 'deleteBackward':
        client?.deleteBackward();
      case 'submit':
        client?.submit();
      default:
        throw MissingPluginException('Unknown method ${call.method}');
    }
  }
}
