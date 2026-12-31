import Foundation

/// A piece of text for the interface: a key of the string catalogue and what fills its placeholders.
/// The career never builds sentences itself, so that every word can be translated.
struct LocalisedText: Codable, Hashable {
    var key: String
    var arguments: [String]

    init(_ key: String, _ arguments: [String] = []) {
        self.key = key
        self.arguments = arguments
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.value(.key, "")
        arguments = try c.value(.arguments, [])
    }
}

enum CareerText {
    /// Amounts of money travel as arguments with this mark in front, so that the interface
    /// can format them for the language in use.
    static let moneyMark = "¤"

    static func money(_ amount: Int) -> String {
        moneyMark + String(amount)
    }

    static func amount(from argument: String) -> Int? {
        guard argument.hasPrefix(moneyMark) else { return nil }
        return Int(argument.dropFirst(moneyMark.count))
    }

    /// The arguments ready to be put into the translated sentence.
    static func display(_ arguments: [String], money format: (Int) -> String) -> [String] {
        arguments.map { argument in amount(from: argument).map(format) ?? argument }
    }
}

extension KeyedDecodingContainer {
    /// Reads a field that an older save may not have.
    func value<T: Decodable>(_ key: Key, _ fallback: @autoclosure () -> T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback()
    }
}
