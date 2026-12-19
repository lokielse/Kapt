import Foundation

/// Evaluates simple arithmetic typed into size fields (`1280/2`), like Kap's `string-math`.
/// Supports `+ - * /`, parentheses, decimals and unary minus. Returns `nil` on any error.
public enum ArithmeticInput {
    public static func evaluate(_ text: String) -> Double? {
        var parser = Parser(Array(text.filter { !$0.isWhitespace }))
        guard !parser.chars.isEmpty, let value = parser.expression(), parser.index == parser.chars.count,
              value.isFinite else { return nil }
        return value
    }

    private struct Parser {
        let chars: [Character]
        var index = 0
        init(_ chars: [Character]) { self.chars = chars }

        private var current: Character? { index < chars.count ? chars[index] : nil }

        mutating func expression() -> Double? {
            guard var value = term() else { return nil }
            while let op = current, op == "+" || op == "-" {
                index += 1
                guard let rhs = term() else { return nil }
                value = op == "+" ? value + rhs : value - rhs
            }
            return value
        }

        mutating func term() -> Double? {
            guard var value = factor() else { return nil }
            while let op = current, op == "*" || op == "/" {
                index += 1
                guard let rhs = factor() else { return nil }
                if op == "/" {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                } else {
                    value *= rhs
                }
            }
            return value
        }

        mutating func factor() -> Double? {
            guard let c = current else { return nil }
            if c == "-" {
                index += 1
                return factor().map { -$0 }
            }
            if c == "(" {
                index += 1
                guard let value = expression(), current == ")" else { return nil }
                index += 1
                return value
            }
            let start = index
            while let d = current, d.isNumber || d == "." { index += 1 }
            guard index > start else { return nil }
            return Double(String(chars[start..<index]))
        }
    }
}
