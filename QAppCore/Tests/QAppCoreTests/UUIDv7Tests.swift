import XCTest
import QAppCore

final class UUIDv7Tests: XCTestCase {
    func testGeneratedIDsAreVersion7WithVariantAndStrictlyIncreasing() {
        var ids: [QID] = []
        ids.reserveCapacity(2000)
        for _ in 0..<2000 { ids.append(QID.v7()) }

        XCTAssertEqual(Set(ids).count, ids.count)
        for (previous, next) in zip(ids, ids.dropFirst()) {
            XCTAssertLessThan(previous, next)
        }
        for id in ids {
            let bytes = id.bytes
            XCTAssertEqual(bytes.count, 16)
            XCTAssertEqual(bytes[6] >> 4, 7)
            XCTAssertEqual(bytes[8] & 0xC0, 0x80)
        }
        let firstMillis = ids[0].hi >> 16
        let nowMillis = UInt64(Date().timeIntervalSince1970 * 1000)
        XCTAssertLessThanOrEqual(abs(Int64(firstMillis) - Int64(nowMillis)), 10_000)
    }

    func testBytesStringRoundTripAndParsing() {
        let id = QID.v7()
        XCTAssertEqual(QID(bytes: id.bytes), id)
        XCTAssertNil(QID(bytes: [1, 2, 3]))
        XCTAssertEqual(QID(uuidString: id.description), id)
        XCTAssertEqual(QID(uuidString: id.description.uppercased()), id)
        XCTAssertNil(QID(uuidString: "not-a-uuid"))
        XCTAssertNil(QID(uuidString: String(id.description.dropLast())))
        XCTAssertEqual(id.description.count, 36)
        XCTAssertEqual(id.description.filter { $0 == "-" }.count, 4)
        XCTAssertEqual(id.description, id.description.lowercased())
    }

    func testOrderingMatchesUnsignedByteOrder() {
        let ids = (0..<100).map { _ in QID.v7() }
        XCTAssertEqual(ids.sorted(), ids)
        for lhs in ids {
            for rhs in ids {
                XCTAssertEqual(lhs < rhs, lhs.bytes.lexicographicallyPrecedes(rhs.bytes))
            }
        }
        XCTAssertLessThan(QID(hi: 0, lo: UInt64.max), QID(hi: 1, lo: 0))
        XCTAssertLessThan(QID(hi: 5, lo: 1), QID(hi: 5, lo: 2))
        XCTAssertEqual(QID(hi: 5, lo: 2), QID(hi: 5, lo: 2))
    }
}
