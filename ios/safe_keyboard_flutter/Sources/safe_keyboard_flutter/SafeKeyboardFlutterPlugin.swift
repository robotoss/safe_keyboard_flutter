import Flutter
import UIKit

/// Shows the system keyboard for the focused Flutter field.
public final class SafeKeyboardFlutterPlugin: NSObject, FlutterPlugin {
  private let channel: FlutterMethodChannel
  private let containerView: () -> UIView?
  private var inputView: SafeInputView?
  private(set) var activeFieldId: Int?

  init(channel: FlutterMethodChannel, containerView: @escaping () -> UIView?) {
    self.channel = channel
    self.containerView = containerView
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "safe_keyboard_flutter", binaryMessenger: registrar.messenger())
    let plugin = SafeKeyboardFlutterPlugin(channel: channel) { [weak registrar] in
      registrar?.viewController?.view
    }
    registrar.addMethodCallDelegate(plugin, channel: channel)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    reset()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Int] ?? [:]
    let fieldId = arguments["fieldId"]
    let textLength = arguments["textLength"] ?? 0

    switch call.method {
    case "show":
      guard let fieldId else { return result(FlutterMethodNotImplemented) }
      show(
        fieldId: fieldId, textLength: textLength, isAutofillEnabled: arguments["autofill"] == 1)
    case "updateTextLength":
      if fieldId == activeFieldId { inputView?.syncTextLength(textLength) }
    case "hide":
      if fieldId == activeFieldId { reset() }
    case "reset":
      reset()
    default:
      return result(FlutterMethodNotImplemented)
    }
    result(nil)
  }

  private func show(fieldId: Int, textLength: Int, isAutofillEnabled: Bool) {
    guard let view = inputView ?? attachInputView() else {
      NSLog("SafeKeyboard: no view controller is attached")
      return
    }
    activeFieldId = fieldId
    view.syncTextLength(textLength)
    let contentType: UITextContentType? = isAutofillEnabled ? .password : nil
    if view.textContentType != contentType {
      view.textContentType = contentType
      view.reloadInputViews()
    }
    view.becomeFirstResponder()
  }

  private func reset() {
    inputView?.resignFirstResponder()
    inputView?.removeFromSuperview()
    inputView = nil
    activeFieldId = nil
  }

  private func attachInputView() -> SafeInputView? {
    guard let container = containerView() else { return nil }
    let view = SafeInputView(frame: .zero)
    view.delegate = self
    container.addSubview(view)
    inputView = view
    return view
  }

  private func send(_ method: String, text: String? = nil) {
    guard let activeFieldId else { return }
    var arguments: [String: Any] = ["fieldId": activeFieldId]
    arguments["text"] = text
    channel.invokeMethod(method, arguments: arguments)
  }
}

extension SafeKeyboardFlutterPlugin: SafeInputViewDelegate {
  func inputView(_ view: SafeInputView, didInsert text: String) {
    send("insertText", text: text)
  }

  func inputViewDidSelectAll(_ view: SafeInputView) {
    send("selectAll")
  }

  func inputViewDidDeleteBackward(_ view: SafeInputView) {
    send("deleteBackward")
  }

  func inputViewDidSubmit(_ view: SafeInputView) {
    send("submit")
  }
}
