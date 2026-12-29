import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'platform/keyboard_platform.dart';
import 'secret/secret_buffer.dart';

/// What the controller needs to know about the text field it is used in.
abstract interface class SecureField {
  /// The most characters that can be typed, `null` without a limit.
  int? get maxLength;

  /// The position of the field in physical pixels if a password manager may
  /// fill it in, otherwise `null`.
  Rect? get autofillFrame;

  /// Called after the text was changed with the keyboard.
  void onTyped();
}

/// Connects a text field with the secure keyboard and stores its text.
///
/// The text is kept in memory that is overwritten with zeros after use. While
/// [isObscured] is set, the text field gets only dots, one for each Unicode
/// code point.
///
/// Notifies its listeners when the text or the selection changes. The
/// controller owns [textEditingController] and [focusNode] and disposes them in
/// [dispose].
class SafeKeyboardEditingController extends ChangeNotifier
    implements KeyboardClient {
  /// Creates a controller, optionally filled with [text].
  SafeKeyboardEditingController({
    String? text,
    required this.textEditingController,
    required this.focusNode,
    this.onSubmitted,
  }) {
    final initialText = text == null || text.isEmpty
        ? textEditingController.text
        : text;
    _secret.replaceRange(0, 0, initialText.runes);
    _updateField(length);
    textEditingController.addListener(_onFieldChanged);
  }

  static const _mask = '\u2022';

  static int _nextFieldId = 0;

  /// The controller to pass to the text field.
  ///
  /// It contains [maskedText], not the real one, while [isObscured] is set.
  final TextEditingController textEditingController;

  /// The focus node to pass to the text field.
  final FocusNode focusNode;

  /// Called when the user presses Enter / Done.
  ///
  /// The field loses focus right after that.
  final VoidCallback? onSubmitted;

  /// The text field, once it has asked for the keyboard.
  @internal
  SecureField? field;

  final KeyboardPlatform? _platform = KeyboardPlatform.instance;
  final int _fieldId = _nextFieldId++;
  final SecretBuffer _secret = SecretBuffer();

  /// The last known state of the text field.
  TextEditingValue _fieldValue = TextEditingValue.empty;

  /// The last length sent to the platform, `null` while the keyboard is hidden.
  int? _reportedLength;

  bool _isObscured = true;

  /// The number of Unicode code points in the text.
  int get length => _secret.length;

  /// The real text.
  ///
  /// Every call creates a string that cannot be wiped. Prefer [useBytes], or
  /// read the text once, when it is needed.
  String get text => _secret.decode();

  /// Replaces the text and moves the caret to its end.
  set text(String newText) => _replace(0, length, newText);

  /// Dots in place of the characters of the text.
  String get maskedText => _mask * length;

  /// Whether the text field gets dots instead of the real text.
  ///
  /// Pass it to `TextField.obscureText`. Clearing it creates a string with the
  /// text after every change.
  bool get isObscured => _isObscured;

  set isObscured(bool value) {
    if (_isObscured == value) return;
    final caret = _selectedRange.end;
    _isObscured = value;
    _updateField(caret);
  }

  /// Without the secure keyboard Flutter edits the text of the field itself.
  bool get _isMasked => _isObscured && _platform != null;

  /// Calls [action] with the text in UTF-8 without creating a string.
  ///
  /// The bytes are overwritten with zeros when [action] returns, or when the
  /// future it returns completes.
  T useBytes<T>(T Function(Uint8List bytes) action) {
    final bytes = _secret.encode();
    void wipe() => bytes.fillRange(0, bytes.length, 0);

    var isPending = false;
    try {
      final result = action(bytes);
      if (result is Future) {
        isPending = true;
        result.whenComplete(wipe).ignore();
      }
      return result;
    } finally {
      if (!isPending) wipe();
    }
  }

  /// Shows the keyboard for this field.
  void showKeyboard() {
    final length = _reportedLength = _selectedRange.end;
    _platform?.show(
      _fieldId,
      length,
      this,
      autofillFrame: field?.autofillFrame,
    );
  }

  /// Tells the password manager that the field has moved.
  @internal
  void updateAutofillFrame(Rect frame) {
    if (_reportedLength != null) {
      _platform?.updateAutofillFrame(_fieldId, frame);
    }
  }

  /// Hides the keyboard if this field owns it.
  void hideKeyboard() {
    _reportedLength = null;
    _platform?.hide(_fieldId);
  }

  /// Removes all text and overwrites its memory.
  void clear() => _replace(0, length, '');

  @override
  void insertText(String text) {
    final range = _selectedRange;
    _type(range.start, range.end, _limit(text, range));
  }

  @override
  void deleteBackward() {
    if (_selectedRange.isCollapsed) {
      deleteCodePoints(1);
    } else {
      _type(_selectedRange.start, _selectedRange.end, '');
    }
  }

  @override
  void deleteCodePoints(int count) {
    final caret = _selectedRange.end;
    _type((caret - count).clamp(0, caret), caret, '');
  }

  @override
  void selectAll() {
    textEditingController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _fieldValue.text.length,
    );
  }

  @override
  void submit() {
    onSubmitted?.call();
    focusNode.unfocus();
  }

  @override
  void dispose() {
    textEditingController.removeListener(_onFieldChanged);
    _platform?.release(_fieldId);
    _secret.wipe();
    textEditingController
      ..clear()
      ..dispose();
    focusNode.dispose();
    super.dispose();
  }

  /// Applies an input from the keyboard.
  void _type(int start, int end, String replacement) {
    // The native side has counted the characters itself, maybe differently.
    if (_reportedLength != null) _reportedLength = -1;
    if (start == end && replacement.isEmpty) {
      _reportLength();
      return;
    }
    _replace(start, end, replacement);
    field?.onTyped();
  }

  /// Cuts [text] so that the field does not exceed its maximum length after
  /// [text] replaces [range].
  ///
  /// The characters are counted the way the field counts them: as dots, or as
  /// the user sees them if the text is visible.
  String _limit(String text, TextRange range) {
    final maxLength = field?.maxLength;
    if (maxLength == null) return text;
    if (_isMasked) {
      final room = maxLength - (length - (range.end - range.start));
      return String.fromCharCodes(text.runes.take(max(0, room)));
    }
    final selection = _fieldValue.selection;
    final before = selection.textBefore(_fieldValue.text);
    final after = selection.textAfter(_fieldValue.text);
    var runes = text.runes.toList();
    while (runes.isNotEmpty &&
        '$before${String.fromCharCodes(runes)}$after'.characters.length >
            maxLength) {
      runes = runes.sublist(0, runes.length - 1);
    }
    return String.fromCharCodes(runes);
  }

  /// The selected code points, or the end of the text without a selection.
  TextRange get _selectedRange {
    final selection = _fieldValue.selection;
    if (!selection.isValid) return TextRange.collapsed(length);
    return TextRange(
      start: _countCodePoints(selection.start),
      end: _countCodePoints(selection.end),
    );
  }

  int _countCodePoints(int fieldOffset) =>
      _fieldValue.text.substring(0, fieldOffset).runes.length;

  void _replace(int start, int end, String replacement) {
    final runes = replacement.runes;
    _secret.replaceRange(start, end, runes);
    _updateField(start + runes.length);
  }

  /// Puts the text into the field with the caret after [caret] code points.
  void _updateField(int caret) {
    final fieldText = _isMasked ? maskedText : text;
    final offset = String.fromCharCodes(fieldText.runes.take(caret)).length;
    final previous = textEditingController.value;
    _fieldValue = TextEditingValue(
      text: fieldText,
      selection: TextSelection.collapsed(offset: offset),
    );
    textEditingController.value = _fieldValue;
    // Another text of the same length looks the same to the field.
    if (previous == _fieldValue) _onFieldChanged();
  }

  void _onFieldChanged() {
    final value = textEditingController.value;
    if (value.text != _fieldValue.text) {
      if (_isMasked) {
        _onMaskedFieldEdited(value);
        return;
      }
      _secret.replaceRange(0, length, value.text.runes);
    }
    _fieldValue = value;
    notifyListeners();
    _reportLength();
  }

  /// Applies an edit made by Flutter, such as a paste or a cut.
  ///
  /// The field contains dots on both sides of the inserted text. The caret is
  /// after it, or where the deleted text was.
  void _onMaskedFieldEdited(TextEditingValue value) {
    final newText = value.text;
    final caret = value.selection.isValid
        ? value.selection.end
        : newText.length;
    // Without dots, the text was replaced as a whole.
    final start = newText.contains(_mask)
        ? min(_selectedRange.start, caret)
        : 0;
    final insertedEnd = newText.contains(_mask) ? caret : newText.length;
    final end = length - (newText.length - insertedEnd);
    final inserted = newText.substring(start, insertedEnd);

    if (end < start || inserted.contains(_mask)) {
      // For example, a redo. The dots must not become the password.
      textEditingController.value = _fieldValue;
    } else {
      _replace(start, end, inserted);
    }
  }

  void _reportLength() {
    if (_reportedLength == null) return;
    final length = _selectedRange.end;
    if (length == _reportedLength) return;
    _reportedLength = length;
    _platform?.updateTextLength(_fieldId, length);
  }
}
