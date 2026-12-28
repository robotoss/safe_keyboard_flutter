import 'package:flutter/widgets.dart';

import 'platform/keyboard_platform.dart';

/// Connects a text field with the secure keyboard.
///
/// The controller owns [textEditingController] and [focusNode] and disposes
/// them in [dispose]. Its [value] always mirrors [textEditingController].
class SafeKeyboardEditingController extends ValueNotifier<TextEditingValue>
    implements KeyboardClient {
  /// Creates a controller, optionally filled with [text].
  SafeKeyboardEditingController({
    String? text,
    required this.textEditingController,
    required this.focusNode,
    this.onSubmitted,
  }) : super(textEditingController.value) {
    textEditingController.addListener(_onTextChanged);
    if (text != null && text.isNotEmpty) this.text = text;
  }

  static int _nextFieldId = 0;

  /// The controller to pass to the text field.
  final TextEditingController textEditingController;

  /// The focus node to pass to the text field.
  final FocusNode focusNode;

  /// Called with the text when the user presses Enter / Done.
  ///
  /// The field loses focus right after that.
  final ValueChanged<String>? onSubmitted;

  final KeyboardPlatform? _platform = KeyboardPlatform.instance;
  final int _fieldId = _nextFieldId++;

  /// The last length sent to the platform, `null` while the keyboard is hidden.
  int? _reportedLength;

  /// The current text.
  String get text => value.text;

  /// Replaces the text and moves the caret to its end.
  set text(String newText) {
    value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newText.length),
    );
  }

  @override
  set value(TextEditingValue newValue) {
    super.value = newValue;
    textEditingController.value = newValue;
  }

  /// The selected range within [text].
  TextSelection get selection => value.selection;

  /// Changes the selected range within [text].
  set selection(TextSelection newSelection) {
    if (newSelection.start > text.length || newSelection.end > text.length) {
      throw FlutterError('Invalid text selection: $newSelection');
    }
    value = value.copyWith(selection: newSelection, composing: TextRange.empty);
  }

  /// Shows the keyboard for this field.
  void showKeyboard() {
    final length = _reportedLength = _lengthBeforeCaret;
    _platform?.show(_fieldId, length, this);
  }

  /// Hides the keyboard if this field owns it.
  void hideKeyboard() {
    _reportedLength = null;
    _platform?.hide(_fieldId);
  }

  /// Removes all text.
  void clear() => text = '';

  @override
  void insertText(String text) {
    final range = _editableRange;
    _replace(range.start, range.end, text);
  }

  @override
  void deleteBackward() {
    final range = _editableRange;
    if (!range.isCollapsed) {
      _replace(range.start, range.end, '');
      return;
    }
    // Emoji and combined letters span several code units, delete them whole.
    final start = range.textBefore(text).characters.skipLast(1).string.length;
    _replace(start, range.end, '');
  }

  @override
  void deleteCodePoints(int count) {
    final range = _editableRange;
    final runes = range.textBefore(text).runes;
    final kept = runes.take((runes.length - count).clamp(0, runes.length));
    _replace(String.fromCharCodes(kept).length, range.end, '');
  }

  @override
  void submit() {
    onSubmitted?.call(text);
    focusNode.unfocus();
  }

  @override
  void dispose() {
    textEditingController.removeListener(_onTextChanged);
    _platform?.release(_fieldId);
    clear();
    textEditingController.dispose();
    focusNode.dispose();
    super.dispose();
  }

  /// The selection, or the end of the text when nothing has been selected yet.
  TextRange get _editableRange => value.selection.isValid
      ? value.selection
      : TextRange.collapsed(text.length);

  int get _lengthBeforeCaret =>
      TextRange.collapsed(_editableRange.end)
          .textBefore(text)
          .characters
          .length;

  void _replace(int start, int end, String replacement) {
    value = TextEditingValue(
      text: text.replaceRange(start, end, replacement),
      selection: TextSelection.collapsed(offset: start + replacement.length),
    );
  }

  void _onTextChanged() {
    super.value = textEditingController.value;
    if (_reportedLength == null) return;

    final length = _lengthBeforeCaret;
    if (length == _reportedLength) return;
    _reportedLength = length;
    _platform?.updateTextLength(_fieldId, length);
  }
}
