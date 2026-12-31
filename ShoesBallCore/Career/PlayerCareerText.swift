import Foundation

/// One value to be placed into a localised sentence.
enum TextArgument: Codable, Hashable {
    case text(String)
    case number(Int)
    /// Another localisation key (a trait, a role, a boot family): the interface resolves it before formatting.
    case key(String)

    /// The value for `String(format:)`. A `.key` comes back unresolved; use `formatArguments(resolving:)` for those.
    var formatValue: CVarArg {
        switch self {
        case .text(let value), .key(let value): return value
        case .number(let value): return value
        }
    }
}

/// A sentence for the interface, as a localisation key and what goes into its placeholders.
/// The core never builds user-facing sentences itself, so that every language reads naturally.
struct KeyedText: Codable, Hashable {
    var key: String
    var arguments: [TextArgument]

    init(_ key: String, _ arguments: [TextArgument] = []) {
        self.key = key
        self.arguments = arguments
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = c.lenient(.key, or: "")
        arguments = c.lenient(.arguments, or: [])
    }

    /// Arguments in the order `String(format:)` expects them.
    var formatArguments: [CVarArg] { arguments.map(\.formatValue) }

    /// The same, with nested keys turned into text by the caller's lookup.
    func formatArguments(resolving lookup: (String) -> String) -> [CVarArg] {
        arguments.map { argument -> CVarArg in
            if case .key(let key) = argument { return lookup(key) }
            return argument.formatValue
        }
    }

    /// Every localisation key this sentence needs.
    var keys: [String] {
        [key] + arguments.compactMap { argument -> String? in
            if case .key(let key) = argument { return key }
            return nil
        }
    }
}

extension KeyedDecodingContainer {
    /// Reads a field that an older or damaged save may not have, falling back instead of failing the whole load.
    func lenient<T: Decodable>(_ key: Key, or fallback: @autoclosure () -> T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback()
    }
}
