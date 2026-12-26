import Foundation

/// 16 字节、按字节序可比较的标识符。生成规则与 Kotlin 版 `Uuid.generateV7()` 一致：
/// 48 位毫秒时间戳 + 版本 7 + 12 位单调计数器（rand_a）+ 62 位随机尾段（rand_b，variant 10）。
public struct QID: Hashable, Comparable, Sendable, Identifiable, CustomStringConvertible {
    public let hi: UInt64
    public let lo: UInt64

    public var id: QID { self }

    public init(hi: UInt64, lo: UInt64) {
        self.hi = hi
        self.lo = lo
    }

    public init?(bytes: [UInt8]) {
        guard bytes.count == 16 else { return nil }
        var high: UInt64 = 0
        var low: UInt64 = 0
        for i in 0..<8 { high = (high << 8) | UInt64(bytes[i]) }
        for i in 8..<16 { low = (low << 8) | UInt64(bytes[i]) }
        self.hi = high
        self.lo = low
    }

    public init?(uuidString: String) {
        let chars = Array(uuidString)
        guard chars.count == 36 else { return nil }
        var hex = ""
        hex.reserveCapacity(32)
        for (index, char) in chars.enumerated() {
            if index == 8 || index == 13 || index == 18 || index == 23 {
                guard char == "-" else { return nil }
            } else {
                guard char.isHexDigit else { return nil }
                hex.append(char)
            }
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(16)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes: bytes)
    }

    public var bytes: [UInt8] {
        var result = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 { result[i] = UInt8(truncatingIfNeeded: hi >> (56 - 8 * i)) }
        for i in 0..<8 { result[8 + i] = UInt8(truncatingIfNeeded: lo >> (56 - 8 * i)) }
        return result
    }

    public var description: String {
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let indexes = [8, 12, 16, 20]
        var result = ""
        for (index, char) in hex.enumerated() {
            if indexes.contains(index) { result.append("-") }
            result.append(char)
        }
        return result
    }

    public static func < (lhs: QID, rhs: QID) -> Bool {
        lhs.hi == rhs.hi ? lhs.lo < rhs.lo : lhs.hi < rhs.hi
    }

    /// 生成新的 UUID v7；同一毫秒内严格递增，时钟回拨时继续使用上次时间戳并递增计数器。
    public static func v7() -> QID { QIDGenerator.shared.next() }
}

private final class QIDGenerator: @unchecked Sendable {
    static let shared = QIDGenerator()

    private let lock = NSLock()
    private var lastMillis: Int64 = 0
    private var counter: UInt16 = 0

    func next() -> QID {
        lock.lock()
        defer { lock.unlock() }

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        if now > lastMillis {
            lastMillis = now
            counter = UInt16.random(in: 0...0x07FF)
        } else if counter < 0x0FFF {
            counter += 1
        } else {
            lastMillis += 1
            counter = UInt16.random(in: 0...0x07FF)
        }

        let hi = (UInt64(lastMillis) << 16) | 0x7000 | UInt64(counter)
        let lo = (UInt64.random(in: UInt64.min...UInt64.max) & 0x3FFF_FFFF_FFFF_FFFF) | 0x8000_0000_0000_0000
        return QID(hi: hi, lo: lo)
    }
}
