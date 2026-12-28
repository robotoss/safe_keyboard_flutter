import UIKit

/// Receives keyboard events from `SafeInputView`.
protocol SafeInputViewDelegate: AnyObject {
  func inputView(_ view: SafeInputView, didInsert text: String)
  func inputViewDidDeleteBackward(_ view: SafeInputView)
  func inputViewDidSubmit(_ view: SafeInputView)
}

/// An invisible text editor without a text buffer.
///
/// It forwards input to `inputDelegate` and only remembers how many characters
/// precede the caret. `isSecureTextEntry` makes iOS use the system keyboard
/// instead of third-party ones and turns off dictation and predictions.
final class SafeInputView: UIView, UIKeyInput {
  weak var inputDelegate: SafeInputViewDelegate?

  /// Number of characters before the caret, reported by Flutter.
  var textLength = 0

  // MARK: UITextInputTraits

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

  // MARK: UIKeyInput

  var hasText: Bool { textLength > 0 }

  func insertText(_ text: String) {
    guard text != "\n" else {
      inputDelegate?.inputViewDidSubmit(self)
      return
    }
    textLength += text.count
    inputDelegate?.inputView(self, didInsert: text)
  }

  func deleteBackward() {
    textLength = max(0, textLength - 1)
    inputDelegate?.inputViewDidDeleteBackward(self)
  }
}
