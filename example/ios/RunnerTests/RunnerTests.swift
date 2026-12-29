import Flutter
import UIKit
import XCTest

@testable import safe_keyboard_flutter

/// Records the messages sent to Dart.
private final class RecordingMessenger: NSObject, FlutterBinaryMessenger {
  var calls: [FlutterMethodCall] = []

  func send(onChannel channel: String, message: Data?) {
    calls.append(FlutterStandardMethodCodec.sharedInstance().decodeMethodCall(message!))
  }

  func send(
    onChannel channel: String, message: Data?, binaryReply callback: FlutterBinaryReply? = nil
  ) {
    send(onChannel: channel, message: message)
  }

  func setMessageHandlerOnChannel(
    _ channel: String, binaryMessageHandler handler: FlutterBinaryMessageHandler? = nil
  ) -> FlutterBinaryMessengerConnection { 0 }

  func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

/// Counts the changes reported to the system.
private final class RecordingInputDelegate: NSObject, UITextInputDelegate {
  weak var view: SafeInputView?
  var lengths: [Int?] = []

  func selectionWillChange(_ textInput: UITextInput?) {}
  func selectionDidChange(_ textInput: UITextInput?) {}
  func textWillChange(_ textInput: UITextInput?) { lengths.append(view?.textLength) }
  func textDidChange(_ textInput: UITextInput?) { lengths.append(view?.textLength) }

  @available(iOS 18.4, *)
  func conversationContext(
    _ context: UIConversationContext?, didChange textInput: UITextInput?
  ) {}
}

/// Records the plugin registered in it.
private final class FakeRegistrar: NSObject, FlutterPluginRegistrar {
  let binaryMessenger = RecordingMessenger()
  let viewController: UIViewController? = nil
  var delegate: FlutterPlugin?

  func messenger() -> FlutterBinaryMessenger { binaryMessenger }
  func textures() -> FlutterTextureRegistry { fatalError("Not used") }
  func register(_ factory: FlutterPlatformViewFactory, withId factoryId: String) {}
  func register(
    _ factory: FlutterPlatformViewFactory, withId factoryId: String,
    gestureRecognizersBlockingPolicy: FlutterPlatformViewGestureRecognizersBlockingPolicy
  ) {}
  func publish(_ value: NSObject) {}
  func addMethodCallDelegate(_ delegate: FlutterPlugin, channel: FlutterMethodChannel) {
    self.delegate = delegate
  }
  func addApplicationDelegate(_ delegate: FlutterPlugin) {}
  func addSceneDelegate(_ delegate: FlutterSceneLifeCycleDelegate) {}
  func lookupKey(forAsset asset: String) -> String { asset }
  func lookupKey(forAsset asset: String, fromPackage package: String) -> String { asset }
  func valuePublished(byPlugin pluginKey: String) -> NSObject? { nil }
}

final class RunnerTests: XCTestCase {
  private let messenger = RecordingMessenger()
  private var container: UIView!
  private var plugin: SafeKeyboardFlutterPlugin!

  private var inputView: SafeInputView? {
    container.subviews.compactMap { $0 as? SafeInputView }.first
  }

  override func setUpWithError() throws {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = try XCTUnwrap(scene.windows.first)
    container = UIView()
    window.addSubview(container)
    let channel = FlutterMethodChannel(name: "test", binaryMessenger: messenger)
    plugin = SafeKeyboardFlutterPlugin(channel: channel) { [unowned self] in container }
  }

  override func tearDown() {
    call("reset")
    container.removeFromSuperview()
  }

  @discardableResult
  private func call(_ method: String, _ arguments: [String: Int]? = nil) -> Any? {
    var response: Any?
    plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) { response = $0 }
    return response
  }

  private func show(_ fieldId: Int, textLength: Int = 0) {
    call("show", ["fieldId": fieldId, "textLength": textLength])
  }

  func testShowTakesTheKeyboard() throws {
    show(1, textLength: 2)
    let view = try XCTUnwrap(inputView)
    XCTAssertTrue(view.isFirstResponder)
    XCTAssertEqual(view.textLength, 2)
    XCTAssertEqual(plugin.activeFieldId, 1)
  }

  func testInputIsPrivate() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    XCTAssertTrue(view.isSecureTextEntry)
    XCTAssertEqual(view.autocorrectionType, .no)
    XCTAssertEqual(view.autocapitalizationType, .none)
    XCTAssertEqual(view.spellCheckingType, .no)
    XCTAssertEqual(view.smartQuotesType, .no)
    XCTAssertEqual(view.smartDashesType, .no)
    XCTAssertEqual(view.smartInsertDeleteType, .no)
    XCTAssertEqual(view.returnKeyType, .done)
    XCTAssertFalse(view.isAccessibilityElement)
  }

  func testSendsInputOfTheActiveField() throws {
    show(1)
    show(2, textLength: 1)
    let view = try XCTUnwrap(inputView)
    view.insertText("я😀")
    view.deleteBackward()
    view.insertText("\n")

    XCTAssertEqual(messenger.calls.map(\.method), ["insertText", "insertText", "deleteBackward", "submit"])
    let arguments = messenger.calls.map { $0.arguments as? [String: AnyHashable] }
    XCTAssertEqual(
      arguments,
      [
        ["fieldId": 2, "text": "я"], ["fieldId": 2, "text": "😀"], ["fieldId": 2], ["fieldId": 2],
      ])
  }

  func testTracksOnlyTheLength() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    XCTAssertFalse(view.hasText)
    view.insertText("я👍🏽")
    XCTAssertEqual(view.textLength, 3)
    XCTAssertTrue(view.hasText)
    view.insertText("\n")
    XCTAssertEqual(view.textLength, 3)
    view.deleteBackward()
    XCTAssertEqual(view.textLength, 2)
    for _ in 0..<3 { view.deleteBackward() }
    XCTAssertEqual(view.textLength, 0)
    XCTAssertFalse(view.hasText)
  }

  func testHasTextStartsWithTheFirstCharacter() {
    let view = SafeInputView()
    XCTAssertEqual(view.textLength, 0)
    XCTAssertFalse(view.hasText)
    view.syncTextLength(1)
    XCTAssertTrue(view.hasText)
  }

  func testShowsTheSystemOnlyMaskCharacters() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    view.insertText("я👍🏽")

    let start = view.beginningOfDocument
    let caret = try XCTUnwrap(view.selectedTextRange)
    XCTAssertTrue(caret.isEmpty)
    XCTAssertEqual(view.offset(from: start, to: caret.start), 3)
    XCTAssertEqual(view.compare(caret.end, to: view.endOfDocument), .orderedSame)

    let all = try XCTUnwrap(view.textRange(from: view.endOfDocument, to: start))
    XCTAssertFalse(all.isEmpty)
    XCTAssertEqual(view.text(in: all), "\u{2022}\u{2022}\u{2022}")
    let last = try XCTUnwrap(view.position(from: caret.start, offset: -1))
    let beforeCaret = try XCTUnwrap(view.textRange(from: last, to: caret.start))
    XCTAssertEqual(view.text(in: beforeCaret), "\u{2022}")
    view.deleteBackward()
    XCTAssertEqual(view.text(in: beforeCaret), "")
    XCTAssertEqual(view.text(in: all), "\u{2022}\u{2022}")
    view.deleteBackward()
    XCTAssertEqual(view.text(in: beforeCaret), "")

    XCTAssertNil(view.markedTextRange)
  }

  func testMovesPositionsInsideTheText() throws {
    let view = SafeInputView()
    view.syncTextLength(2)
    let start = view.beginningOfDocument
    let end = view.endOfDocument
    XCTAssertNil(view.position(from: start, offset: -1))
    XCTAssertNil(view.position(from: end, offset: 1))
    let middle = try XCTUnwrap(view.position(from: end, offset: -1))
    XCTAssertEqual(view.offset(from: start, to: middle), 1)
    XCTAssertEqual(view.offset(from: middle, to: start), -1)
    XCTAssertEqual(view.compare(start, to: middle), .orderedAscending)
    XCTAssertEqual(view.compare(end, to: middle), .orderedDescending)
    for (direction, offset) in [
      (UITextLayoutDirection.right, 2), (.down, 2), (.left, 0), (.up, 0),
    ] {
      let moved = try XCTUnwrap(view.position(from: middle, in: direction, offset: 1))
      XCTAssertEqual(view.offset(from: start, to: moved), offset)
      let range = try XCTUnwrap(view.textRange(from: start, to: end))
      let farthest = try XCTUnwrap(view.position(within: range, farthestIn: direction))
      XCTAssertEqual(view.offset(from: start, to: farthest), offset)
    }
  }

  func testIgnoresPositionsOfOtherViews() {
    let view = SafeInputView()
    view.syncTextLength(2)
    let foreign = UITextPosition()
    XCTAssertEqual(view.offset(from: foreign, to: view.endOfDocument), 0)
    XCTAssertNil(view.position(from: foreign, offset: 0))
    XCTAssertNil(view.textRange(from: foreign, to: view.endOfDocument))
    XCTAssertNil(view.text(in: UITextRange()))
  }

  func testReplacesOnlyTheTextBeforeTheCaret() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    view.insertText("abc")
    messenger.calls.removeAll()
    let last = try XCTUnwrap(view.position(from: view.endOfDocument, offset: -1))

    let first = try XCTUnwrap(view.textRange(from: view.beginningOfDocument, to: last))
    view.replace(first, withText: "x")
    XCTAssertEqual(messenger.calls.count, 0)

    let tail = try XCTUnwrap(view.textRange(from: last, to: view.endOfDocument))
    view.replace(tail, withText: "xy")
    XCTAssertEqual(
      messenger.calls.map(\.method), ["deleteBackward", "insertText", "insertText"])
    XCTAssertEqual(view.textLength, 4)
  }

  func testOffersOnlyTheAllowedFieldsToPasswordManagers() {
    show(1)
    XCTAssertNil(inputView?.textContentType)
    call("show", ["fieldId": 2, "autofill": 1])
    XCTAssertEqual(inputView?.textContentType, .password)
    call("show", ["fieldId": 3, "autofill": 0])
    XCTAssertNil(inputView?.textContentType)
  }

  /// iOS deletes the text before the caret first, then inserts the password.
  func testReplacesTheWholeTextWithThePassword() throws {
    for textLength in [0, 2] {
      show(1, textLength: textLength)
      let view = try XCTUnwrap(inputView)
      messenger.calls.removeAll()
      if textLength > 0 {
        let all = view.textRange(from: view.beginningOfDocument, to: view.endOfDocument)
        view.replace(try XCTUnwrap(all), withText: "")
      }
      view.insertText("ab")
      XCTAssertEqual(
        messenger.calls.map(\.method),
        Array(repeating: "deleteBackward", count: textLength)
          + ["selectAll", "insertText", "insertText"])
      XCTAssertEqual(view.textLength, 2)
    }
  }

  func testKeepsTheTextAfterTheCaretWhileTyping() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    view.insertText("👍🏽")
    view.insertText("ab")
    XCTAssertFalse(messenger.calls.map(\.method).contains("selectAll"))
  }

  func testInsertsComposedTextAtOnce() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    view.setMarkedText("é", selectedRange: NSRange(location: 1, length: 0))
    view.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
    view.setMarkedText(nil, selectedRange: NSRange(location: 0, length: 0))
    XCTAssertEqual(messenger.calls.map(\.method), ["insertText"])
    XCTAssertEqual(view.textLength, 1)
  }

  func testReportsOnlyChangesMadeByFlutter() {
    let view = SafeInputView()
    let recorder = RecordingInputDelegate()
    recorder.view = view
    view.inputDelegate = recorder
    view.insertText("ab")
    view.deleteBackward()
    view.syncTextLength(1)
    XCTAssertEqual(recorder.lengths, [])
    view.syncTextLength(5)
    XCTAssertEqual(recorder.lengths, [1, 5])
  }

  func testOnlyTheActiveFieldUpdatesTheLength() {
    show(1)
    call("updateTextLength", ["fieldId": 2, "textLength": 9])
    XCTAssertEqual(inputView?.textLength, 0)
    call("updateTextLength", ["fieldId": 1, "textLength": 5])
    XCTAssertEqual(inputView?.textLength, 5)
  }

  func testOnlyTheActiveFieldHidesTheKeyboard() {
    show(1)
    show(2)
    call("hide", ["fieldId": 1])
    XCTAssertEqual(container.subviews.count, 1)

    let view = inputView
    call("hide", ["fieldId": 2])
    XCTAssertNil(inputView)
    XCTAssertNil(plugin.activeFieldId)
    XCTAssertEqual(view?.isFirstResponder, false)
  }

  func testResetRemovesTheView() {
    show(1)
    call("reset")
    XCTAssertNil(inputView)
    show(1)
    XCTAssertEqual(inputView?.isFirstResponder, true)
  }

  func testRejectsUnknownCalls() {
    XCTAssertTrue(call("unknown") as AnyObject === FlutterMethodNotImplemented)
    XCTAssertTrue(call("show") as AnyObject === FlutterMethodNotImplemented)
    XCTAssertNil(call("reset"))
  }

  func testAnswersEveryCall() {
    for method in ["show", "updateTextLength", "hide", "reset"] {
      var answers = 0
      plugin.handle(FlutterMethodCall(methodName: method, arguments: ["fieldId": 1])) {
        XCTAssertNil($0)
        answers += 1
      }
      XCTAssertEqual(answers, 1, method)
    }
  }

  func testLengthIsZeroByDefault() {
    call("show", ["fieldId": 1])
    XCTAssertEqual(inputView?.textLength, 0)
  }

  func testDetachingRemovesTheView() {
    show(1)
    plugin.detachFromEngine(for: FakeRegistrar())
    XCTAssertNil(inputView)
  }

  func testRegistersItself() throws {
    let registrar = FakeRegistrar()
    SafeKeyboardFlutterPlugin.register(with: registrar)
    let registered = try XCTUnwrap(registrar.delegate as? SafeKeyboardFlutterPlugin)

    // There is no view controller to show the keyboard in.
    registered.handle(FlutterMethodCall(methodName: "show", arguments: ["fieldId": 1])) { _ in }
    XCTAssertNil(registered.activeFieldId)
  }
}
