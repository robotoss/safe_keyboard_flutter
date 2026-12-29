import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'platform/keyboard_platform.dart';
import 'safe_keyboard_editing_controller.dart';

/// Replaces the keyboard of the text field in [child] with the secure one.
///
/// The text field must use the `textEditingController` and `focusNode` of
/// [controller]. Its `autofillHints` must not be `null`, which is the default
/// of `TextFormField`. Everything else works as in any other text field, except
/// that `inputFormatters` are not applied to typed text.
///
/// Password managers can fill the field in if its `autofillHints` contain
/// [AutofillHints.password].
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
  /// Elsewhere the field keeps the default keyboard.
  static bool get isSupported => KeyboardPlatform.instance != null;

  @override
  State<SafeKeyboardFlutter> createState() => _SafeKeyboardFlutterState();
}

class _SafeKeyboardFlutterState extends State<SafeKeyboardFlutter>
    implements SecureField {
  /// The field that was the last one to ask for the keyboard.
  static _SafeKeyboardFlutterState? _active;

  /// The text field, once it has asked for the keyboard.
  EditableTextState? _field;

  String? _lastText;
  Rect? _lastFrame;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(SafeKeyboardFlutter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    _detach(oldWidget.controller);
    _attach();
    if (widget.controller.focusNode.hasFocus) _showKeyboard();
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
    _detach(widget.controller);
    super.dispose();
  }

  void _attach() {
    widget.controller
      ..field = this
      ..addListener(_onChanged);
    widget.controller.focusNode.addListener(_checkAutofillHints);
  }

  void _detach(SafeKeyboardEditingController controller) {
    controller.focusNode.removeListener(_checkAutofillHints);
    // Another widget may have taken the controller over in the same frame.
    if (controller.field == this) controller.field = null;
    controller
      ..removeListener(_onChanged)
      ..hideKeyboard();
  }

  @override
  Widget build(BuildContext context) {
    if (!SafeKeyboardFlutter.isSupported) return widget.child;

    Widget child = _InputScope(
      onAttach: (client) =>
          _field = client is EditableTextState ? client : null,
      onShow: _showKeyboard,
      onClose: _onClose,
      onLayout: _onLayout,
      child: widget.child,
    );
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      child = Shortcuts(shortcuts: _iosShortcuts, child: child);
    }
    final mediaQuery = MediaQuery.maybeOf(context);
    if (mediaQuery == null) return child;
    return MediaQuery(
      // The system menu works only with the Flutter text input.
      data: mediaQuery.copyWith(supportsShowingSystemContextMenu: false),
      child: child,
    );
  }

  /// Without the hints the field does not look for [_InputScope].
  void _checkAutofillHints() {
    assert(() {
      final field = widget.controller.focusNode.context
          ?.findAncestorStateOfType<EditableTextState>();
      if (!SafeKeyboardFlutter.isSupported ||
          field == null ||
          field.widget.autofillHints != null) {
        return true;
      }
      throw FlutterError(
        'The text field in SafeKeyboardFlutter uses the ordinary keyboard, '
        'because its autofillHints are null.\n'
        'This is the default of TextFormField. Pass '
        '`autofillHints: const []`, or `const [AutofillHints.password]` to '
        'let password managers fill the field in.',
      );
    }());
  }

  @override
  int? get maxLength {
    for (final formatter in _field?.widget.inputFormatters ?? const []) {
      if (formatter is LengthLimitingTextInputFormatter &&
          formatter.maxLengthEnforcement != MaxLengthEnforcement.none) {
        final maxLength = formatter.maxLength;
        // TextField.noMaxLength is negative.
        if (maxLength != null && maxLength > 0) return maxLength;
      }
    }
    return null;
  }

  @override
  Rect? get autofillFrame {
    final field = _field;
    if (field == null ||
        !field.mounted ||
        !(field.widget.autofillHints ?? const []).contains(
          AutofillHints.password,
        )) {
      return null;
    }
    final box = field.renderEditable;
    final frame = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    final scale = View.of(context).devicePixelRatio;
    return Rect.fromLTRB(
      frame.left * scale,
      frame.top * scale,
      frame.right * scale,
      frame.bottom * scale,
    );
  }

  @override
  void onTyped() => _field?.widget.onChanged?.call(
    widget.controller.textEditingController.text,
  );

  /// Called after every frame while the field has focus.
  void _onLayout() {
    final frame = autofillFrame;
    if (frame == null || frame == _lastFrame) return;
    _lastFrame = frame;
    widget.controller.updateAutofillFrame(frame);
  }

  /// Does what the field does itself after an input from Flutter.
  void _onChanged() {
    final text = widget.controller.textEditingController.text;
    if (text == _lastText) return;
    _lastText = text;

    final field = _field;
    if (field == null || !field.mounted) return;
    field.hideToolbar();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!field.mounted) return;
      final selection = field.textEditingValue.selection;
      if (selection.isValid) field.bringIntoView(selection.extent);
    });
  }

  Future<void> _showKeyboard() async {
    _active = this;
    // Flutter hides the keyboard of an ordinary field with a message sent in a
    // microtask. The reply to a later message proves that it was processed.
    await Future<void>.value();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.clearClient');
    if (mounted && _active == this && widget.controller.focusNode.hasFocus) {
      widget.controller.showKeyboard();
    }
  }

  Future<void> _onClose() async {
    // Lets another secure field take the keyboard over without hiding it.
    await Future<void>.value();
    if (!mounted || _active != this || widget.controller.focusNode.hasFocus) {
      return;
    }
    widget.controller.hideKeyboard();
  }

  /// The native view handles Backspace of a hardware keyboard on iOS. Flutter
  /// leaves all its combinations to it, except for the ones with Command.
  static const _iosShortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.backspace, meta: true):
        DoNothingAndStopPropagationTextIntent(),
    SingleActivator(LogicalKeyboardKey.backspace, meta: true, shift: true):
        DoNothingAndStopPropagationTextIntent(),
  };
}

/// Replaces the connection between the text field and the Flutter engine.
///
/// A text field opens its connection through the nearest [AutofillGroup]. This
/// one returns a connection that sends nothing to the native side.
class _InputScope extends AutofillGroup {
  const _InputScope({
    required this.onAttach,
    required this.onShow,
    required this.onClose,
    required this.onLayout,
    required super.child,
  }) : super(onDisposeAction: AutofillContextAction.cancel);

  final ValueChanged<TextInputClient> onAttach;
  final VoidCallback onShow;
  final VoidCallback onClose;
  final VoidCallback onLayout;

  @override
  AutofillGroupState createState() => _InputScopeState();
}

class _InputScopeState extends AutofillGroupState {
  @override
  TextInputConnection attach(
    TextInputClient trigger,
    TextInputConfiguration configuration,
  ) {
    (widget as _InputScope).onAttach(trigger);
    return _SecureConnection(this);
  }
}

class _SecureConnection implements TextInputConnection {
  _SecureConnection(this._scope);

  final _InputScopeState _scope;

  _InputScope get _widget => _scope.widget as _InputScope;

  @override
  bool get attached => true;

  @override
  bool get scribbleInProgress => false;

  /// Called when the field gets focus and on every tap.
  @override
  void show() => _widget.onShow();

  @override
  void close() {
    // The scope is already gone when the whole field is removed.
    if (_scope.mounted) _widget.onClose();
  }

  @override
  void setEditableSizeAndTransform(Size editableBoxSize, Matrix4 transform) =>
      _widget.onLayout();

  /// All other methods describe the field to the engine.
  @override
  void noSuchMethod(Invocation invocation) {}
}
