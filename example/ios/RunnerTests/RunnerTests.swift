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
    show(2)
    let view = try XCTUnwrap(inputView)
    view.insertText("я😀")
    view.deleteBackward()
    view.insertText("\n")

    XCTAssertEqual(messenger.calls.map(\.method), ["insertText", "deleteBackward", "submit"])
    let arguments = messenger.calls.map { $0.arguments as? [String: AnyHashable] }
    XCTAssertEqual(
      arguments, [["fieldId": 2, "text": "я😀"], ["fieldId": 2], ["fieldId": 2]])
  }

  func testTracksOnlyTheLength() throws {
    show(1)
    let view = try XCTUnwrap(inputView)
    XCTAssertFalse(view.hasText)
    view.insertText("я😀")
    XCTAssertEqual(view.textLength, 2)
    XCTAssertTrue(view.hasText)
    view.insertText("\n")
    XCTAssertEqual(view.textLength, 2)
    view.deleteBackward()
    XCTAssertEqual(view.textLength, 1)
    for _ in 0..<2 { view.deleteBackward() }
    XCTAssertEqual(view.textLength, 0)
    XCTAssertFalse(view.hasText)
  }

  func testHasTextStartsWithTheFirstCharacter() {
    let view = SafeInputView()
    XCTAssertEqual(view.textLength, 0)
    XCTAssertFalse(view.hasText)
    view.textLength = 1
    XCTAssertTrue(view.hasText)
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
