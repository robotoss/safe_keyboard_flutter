import XCTest

@testable import safe_keyboard_flutter

class RunnerTests: XCTestCase {
  func testPluginCanBeCreated() {
    XCTAssertNotNil(SafeKeyboardFlutterPlugin())
  }
}
