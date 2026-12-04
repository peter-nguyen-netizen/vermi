import XCTest
@testable import RedisClient

final class ByteFormatTests: XCTestCase {
    func testBytesBelowOneKBAreWhole() {
        XCTAssertEqual(ByteFormat.string(0), "0 B")
        XCTAssertEqual(ByteFormat.string(1023), "1023 B")
    }

    func testOneDecimalAboveBytes() {
        XCTAssertEqual(ByteFormat.string(1024), "1.0 KB")
        XCTAssertEqual(ByteFormat.string(4300), "4.2 KB")
        XCTAssertEqual(ByteFormat.string(Int64(1_363_149)), "1.3 MB")
        XCTAssertEqual(ByteFormat.string(Int64(3) * 1024 * 1024 * 1024), "3.0 GB")
    }

    func testNegativeClampsToZero() {
        XCTAssertEqual(ByteFormat.string(-5), "0 B")
    }
}
