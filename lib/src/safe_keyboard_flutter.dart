import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'platform/keyboard_platform.dart';
import 'safe_keyboard_editing_controller.dart';

/// Shows the secure keyboard while the text field in [child] has focus.
///
/// The text field must use the `textEditingController` and `focusNode` of
/// [controller], and must be `readOnly` with `showCursor: true`. Otherwise
/// Flutter opens its own input connection and copies the whole text to the
/// native side.
class SafeKeyboardFlutter extends StatefulWidget {
  /// Creates a wrapper around a text field.
  const SafeKeyboardFlutter({
    super.key,
    required this.child,
    required this.controller,
  });

  /// The subtree with the text field.
  final Widget child;

  /// The controller of the text field.
  final SafeKeyboardEditingController controller;

  /// Whether the secure keyboard works on this platform.
  ///
  /// Pass it to `TextField.readOnly`, so that the field stays editable with the
  /// default keyboard on the platforms without support.
  static bool get isSupported => KeyboardPlatform.instance != null;

  @override
  State<SafeKeyboardFlutter> createState() => _SafeKeyboardFlutterState();
}

class _SafeKeyboardFlutterState extends State<SafeKeyboardFlutter> {
  SafeKeyboardEditingController get _controller => widget.controller;

  bool get _isSupported => KeyboardPlatform.instance != null;

  @override
  void initState() {
    super.initState();
    _controller.focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(SafeKeyboardFlutter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == _controller) return;
    oldWidget.controller.focusNode.removeListener(_onFocusChanged);
    oldWidget.controller.hideKeyboard();
    _controller.focusNode.addListener(_onFocusChanged);
    _onFocusChanged();
  }

  @override
  void dispose() {
    _controller.focusNode.removeListener(_onFocusChanged);
    _controller.hideKeyboard();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    // Brings back a keyboard that the user has dismissed.
    onPointerUp: (_) => _onFocusChanged(),
    child: widget.child,
  );

  Future<void> _onFocusChanged() async {
    if (!_isSupported) return;

    // Lets the other fields react to the same focus change first.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    if (!_controller.focusNode.hasFocus) {
      _controller.hideKeyboard();
      return;
    }

    assert(_debugCheckTextField());
    // Flutter hides the keyboard of the previous field with an asynchronous
    // message. The reply to this one proves that it has been processed.
    await SystemChannels.textInput.invokeMethod<void>('TextInput.clearClient');
    if (mounted && _controller.focusNode.hasFocus) _controller.showKeyboard();
  }

  bool _debugCheckTextField() {
    void visit(Element element) {
      final widget = element.widget;
      if (widget is EditableText &&
          widget.focusNode == _controller.focusNode &&
          !widget.readOnly) {
        debugPrint(
          'SafeKeyboardFlutter: the text field is not readOnly, so Flutter '
          'sends its text to the native side. Set "readOnly: true" and '
          '"showCursor: true".',
        );
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return true;
  }
}
