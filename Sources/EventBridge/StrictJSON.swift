import Foundation

indirect enum JSONValue {
    case object([String: JSONValue]), array([JSONValue]), string(String), number(String), bool, null
    var string: String? { if case .string(let text) = self { return text }; return nil }
    var integer: Int64? {
        guard case .number(let text) = self, !text.contains(where: { ".eE".contains($0) }) else { return nil }
        return Int64(text)
    }
}

/// Checks keys before building dictionaries. JSONDecoder alone discards duplicates.
struct StrictJSON {
    private let bytes: [UInt8]
    private let maxDepth: Int
    private let deadline: UInt64?
    private let captureRanges: Bool
    private var offset = 0
    private var path: [JSONPathComponent] = []
    private(set) var ranges: [[JSONPathComponent]: Range<Int>] = [:]
    private(set) var childMembers: [[JSONPathComponent]: [JSONPathComponent]] = [:]
    private let decoder = JSONDecoder()

    init(data: Data, maxDepth: Int, deadline: UInt64? = nil, captureRanges: Bool = false) {
        bytes = Array(data)
        self.maxDepth = maxDepth
        self.deadline = deadline
        self.captureRanges = captureRanges
    }

    mutating func parse() throws -> JSONValue {
        guard String(bytes: bytes, encoding: .utf8) != nil else { throw BridgeError.invalidMessage }
        let result = try value(depth: 0)
        try whitespace()
        try checkDeadline(deadline)
        guard offset == bytes.count else { throw BridgeError.invalidMessage }
        return result
    }

    private mutating func whitespace() throws {
        while offset < bytes.count {
            switch bytes[offset] {
            case 9, 10, 13, 32:
                // Avoid rebuilding and searching an array for every padding byte.
                if offset % 1024 == 0 { try checkDeadline(deadline) }
                offset += 1
            default: return
            }
        }
    }

    private mutating func consume(_ byte: UInt8) throws -> Bool {
        try whitespace()
        guard offset < bytes.count && bytes[offset] == byte else { return false }
        offset += 1
        return true
    }

    private mutating func text() throws -> String {
        try whitespace()
        let start = offset
        guard try consume(34) else { throw BridgeError.invalidMessage }
        while offset < bytes.count {
            if offset % 1024 == 0 { try checkDeadline(deadline) }
            let byte = bytes[offset]
            offset += 1
            if byte == 34 { return try decoder.decode(String.self, from: Data(bytes[start..<offset])) }
            if byte == 92 { offset += 1 }
        }
        throw BridgeError.invalidMessage
    }

    private mutating func value(depth: Int) throws -> JSONValue {
        try checkDeadline(deadline)
        try whitespace()
        guard offset < bytes.count else { throw BridgeError.invalidMessage }
        let startOfValue = offset
        defer {
            if captureRanges { ranges[path] = startOfValue..<offset }
        }
        if bytes[offset] == 34 { return .string(try text()) }
        if try consume(123) {
            guard depth < maxDepth else { throw BridgeError.invalidMessage }
            if captureRanges { childMembers[path] = [] }
            var fields: [String: JSONValue] = [:]
            if try consume(125) { return .object(fields) }
            repeat {
                let key = try text()
                guard fields[key] == nil, try consume(58) else { throw BridgeError.invalidMessage }
                if captureRanges {
                    childMembers[path, default: []].append(.key(key))
                    path.append(.key(key))
                }
                fields[key] = try value(depth: depth + 1)
                if captureRanges { path.removeLast() }
                if try consume(125) { return .object(fields) }
            } while try consume(44)
            throw BridgeError.invalidMessage
        }
        if try consume(91) {
            guard depth < maxDepth else { throw BridgeError.invalidMessage }
            if captureRanges { childMembers[path] = [] }
            var values: [JSONValue] = []
            if try consume(93) { return .array(values) }
            repeat {
                if captureRanges {
                    childMembers[path, default: []].append(.index(values.count))
                    path.append(.index(values.count))
                }
                values.append(try value(depth: depth + 1))
                if captureRanges { path.removeLast() }
                if try consume(93) { return .array(values) }
            } while try consume(44)
            throw BridgeError.invalidMessage
        }
        let start = offset
        while offset < bytes.count && ![9, 10, 13, 32, 44, 93, 125].contains(bytes[offset]) {
            if offset % 1024 == 0 { try checkDeadline(deadline) }
            offset += 1
        }
        let token = String(decoding: bytes[start..<offset], as: UTF8.self)
        if token == "true" || token == "false" { return .bool }
        if token == "null" { return .null }
        // Setup scans preserve arbitrary valid numeric lexemes without a floating-point conversion.
        if captureRanges {
            guard Self.isJSONNumber(Array(token.utf8)) else { throw BridgeError.invalidMessage }
            return .number(token)
        }
        // Retain the observer's existing finite-number boundary.
        guard !token.isEmpty, let number = Double(token), number.isFinite,
              (try? decoder.decode(Double.self, from: Data(token.utf8))) != nil else {
            throw BridgeError.invalidMessage
        }
        return .number(token)
    }

    private static func isJSONNumber(_ bytes: [UInt8]) -> Bool {
        var index = 0
        if index < bytes.count, bytes[index] == 45 { index += 1 }
        guard index < bytes.count else { return false }
        if bytes[index] == 48 {
            index += 1
        } else {
            guard (49...57).contains(bytes[index]) else { return false }
            repeat { index += 1 } while index < bytes.count && (48...57).contains(bytes[index])
        }
        if index < bytes.count, bytes[index] == 46 {
            index += 1
            let start = index
            while index < bytes.count && (48...57).contains(bytes[index]) { index += 1 }
            guard index > start else { return false }
        }
        if index < bytes.count, bytes[index] == 69 || bytes[index] == 101 {
            index += 1
            if index < bytes.count, bytes[index] == 43 || bytes[index] == 45 { index += 1 }
            let start = index
            while index < bytes.count && (48...57).contains(bytes[index]) { index += 1 }
            guard index > start else { return false }
        }
        return index == bytes.count
    }
}
