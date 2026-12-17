// Minimal assertion adapter for macOS Command Line Tools without XCTest.
// Test bodies and fixtures remain in ScreenShiftCoreTests; CI uses real XCTest.
import Foundation

var checkFailures = 0
class XCTestCase {
    func setUp() {}
    func tearDown() {}
}
func recordFailure(_ message: String, _ file: StaticString, _ line: UInt) {
    checkFailures += 1
    print("FAIL \(file):\(line): \(message)")
}
func runCheck(_ name: String, _ body: () throws -> Void) {
    let before = checkFailures
    do { try body() } catch { recordFailure("\(name): \(error)", #file, #line) }
    print("\(checkFailures == before ? "PASS" : "FAIL") \(name)")
}
func XCTAssertEqual<T: Equatable>(
    _ lhs: @autoclosure () throws -> T, _ rhs: @autoclosure () throws -> T,
    file: StaticString = #file, line: UInt = #line
) {
    do {
        let a = try lhs(), b = try rhs()
        if a != b { recordFailure("\(a) != \(b)", file, line) }
    } catch { recordFailure("Unexpected error: \(error)", file, line) }
}
func XCTAssertNil<T>(
    _ value: @autoclosure () throws -> T?, file: StaticString = #file, line: UInt = #line
) {
    do {
        if let result = try value() { recordFailure("Expected nil; got \(result)", file, line) }
    } catch { recordFailure("Unexpected error: \(error)", file, line) }
}
func XCTAssertThrowsError<T>(
    _ value: @autoclosure () throws -> T, file: StaticString = #file, line: UInt = #line
) {
    do { _ = try value(); recordFailure("Expected an error", file, line) } catch {}
}
func XCTAssertNoThrow<T>(
    _ value: @autoclosure () throws -> T, file: StaticString = #file, line: UInt = #line
) {
    do { _ = try value() } catch { recordFailure("Unexpected error: \(error)", file, line) }
}
