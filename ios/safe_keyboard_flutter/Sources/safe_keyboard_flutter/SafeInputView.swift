import UIKit

/// Receives keyboard events from `SafeInputView`.
protocol SafeInputViewDelegate: AnyObject {
  func inputView(_ view: SafeInputView, didInsert text: String)
  func inputViewDidSelectAll(_ view: SafeInputView)
  func inputViewDidDeleteBackward(_ view: SafeInputView)
  func inputViewDidSubmit(_ view: SafeInputView)
}

/// An invisible text editor without a text buffer.
///
/// It forwards input to `delegate` and only remembers how many characters
/// precede the caret. `isSecureTextEntry` makes iOS use the system keyboard
/// instead of third-party ones and turns off dictation and predictions.
final class SafeInputView: UIView {
  weak var delegate: SafeInputViewDelegate?
  weak var inputDelegate: UITextInputDelegate?

  /// Number of Unicode code points before the caret.
  private(set) var textLength = 0

  /// Sets the number of code points before the caret after a change in Flutter.
  func syncTextLength(_ length: Int) {
    guard length != textLength else { return }
    inputDelegate?.textWillChange(self)
    textLength = length
    inputDelegate?.textDidChange(self)
  }

  private(set) lazy var tokenizer: UITextInputTokenizer =
    UITextInputStringTokenizer(textInput: self)

  // MARK: UITextInputTraits

  /// `.password` lets iOS suggest a password right away. The key button above
  /// the keyboard is there for every secure field.
  var textContentType: UITextContentType?

  var isSecureTextEntry = true
  var keyboardType: UIKeyboardType = .default
  var returnKeyType: UIReturnKeyType = .done
  var autocorrectionType: UITextAutocorrectionType = .no
  var autocapitalizationType: UITextAutocapitalizationType = .none
  var spellCheckingType: UITextSpellCheckingType = .no
  var smartQuotesType: UITextSmartQuotesType = .no
  var smartDashesType: UITextSmartDashesType = .no
  var smartInsertDeleteType: UITextSmartInsertDeleteType = .no

  override var canBecomeFirstResponder: Bool { true }

  /// VoiceOver announces the Flutter text field instead. UIKit returns `true`
  /// for every text input, even if the property is set to `false`.
  override var isAccessibilityElement: Bool {
    get { false }
    set {}
  }
}

// MARK: UIKeyInput

extension SafeInputView: UIKeyInput {
  var hasText: Bool { textLength > 0 }

  func insertText(_ text: String) {
    guard text != "\n" else {
      delegate?.inputViewDidSubmit(self)
      return
    }
    if textLength == 0, text.count > 1 {
      // Only a password from the password manager comes at once. iOS has
      // deleted the text before the caret, but does not know about the rest.
      delegate?.inputViewDidSelectAll(self)
    }
    // One by one, so that a password from the password manager never becomes
    // a whole string in Dart.
    for scalar in text.unicodeScalars {
      textLength += 1
      delegate?.inputView(self, didInsert: String(scalar))
    }
  }

  func deleteBackward() {
    textLength = max(0, textLength - 1)
    delegate?.inputViewDidDeleteBackward(self)
  }
}

// MARK: UITextInput

private final class Position: UITextPosition {
  let offset: Int

  init(_ offset: Int) { self.offset = offset }
}

private final class Range: UITextRange {
  let from: Int
  let to: Int

  init(_ from: Int, _ to: Int) {
    self.from = min(from, to)
    self.to = max(from, to)
  }

  override var start: UITextPosition { Position(from) }
  override var end: UITextPosition { Position(to) }
  override var isEmpty: Bool { from == to }
}

/// Shows iOS a document of mask characters with the caret at its end.
///
/// With `UIKeyInput` alone, UIKit collects the typed text in its own memory to
/// know the context of the caret. Here it asks for the context instead.
extension SafeInputView: UITextInput {
  private static let mask = "\u{2022}"

  var selectedTextRange: UITextRange? {
    get { Range(textLength, textLength) }
    set {}
  }

  func text(in range: UITextRange) -> String? {
    guard let range = range as? Range else { return nil }
    let count = min(range.to, textLength) - max(range.from, 0)
    return String(repeating: Self.mask, count: max(0, count))
  }

  /// Only text right before the caret can be replaced.
  func replace(_ range: UITextRange, withText text: String) {
    guard let range = range as? Range, range.to == textLength else { return }
    for _ in range.from..<range.to { deleteBackward() }
    insertText(text)
  }

  // Keyboards for secure input do not compose text.
  var markedTextRange: UITextRange? { nil }
  var markedTextStyle: [NSAttributedString.Key: Any]? {
    get { nil }
    set {}
  }
  func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
    if let markedText, !markedText.isEmpty { insertText(markedText) }
  }
  func unmarkText() {}

  // MARK: Positions

  var beginningOfDocument: UITextPosition { Position(0) }
  var endOfDocument: UITextPosition { Position(textLength) }

  func textRange(from: UITextPosition, to: UITextPosition) -> UITextRange? {
    guard let from = from as? Position, let to = to as? Position else { return nil }
    return Range(from.offset, to.offset)
  }

  func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
    guard let position = position as? Position else { return nil }
    let result = position.offset + offset
    return (0...textLength).contains(result) ? Position(result) : nil
  }

  func position(
    from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int
  ) -> UITextPosition? {
    let isForward = direction == .right || direction == .down
    return self.position(from: position, offset: isForward ? offset : -offset)
  }

  func offset(from: UITextPosition, to: UITextPosition) -> Int {
    guard let from = from as? Position, let to = to as? Position else { return 0 }
    return to.offset - from.offset
  }

  func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
    let distance = offset(from: position, to: other)
    if distance == 0 { return .orderedSame }
    return distance > 0 ? .orderedAscending : .orderedDescending
  }

  // MARK: Geometry, meaningless for an invisible view

  func position(
    within range: UITextRange, farthestIn direction: UITextLayoutDirection
  ) -> UITextPosition? {
    direction == .right || direction == .down ? range.end : range.start
  }
  func characterRange(
    byExtending position: UITextPosition, in direction: UITextLayoutDirection
  ) -> UITextRange? { nil }
  func baseWritingDirection(
    for position: UITextPosition, in direction: UITextStorageDirection
  ) -> NSWritingDirection { .natural }
  func setBaseWritingDirection(_ direction: NSWritingDirection, for range: UITextRange) {}
  func firstRect(for range: UITextRange) -> CGRect { .zero }
  func caretRect(for position: UITextPosition) -> CGRect { .zero }
  func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
  func closestPosition(to point: CGPoint) -> UITextPosition? { endOfDocument }
  func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
    range.end
  }
  func characterRange(at point: CGPoint) -> UITextRange? { nil }
}
