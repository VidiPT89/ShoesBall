import XCTest
@testable import ShoesBallCore

/// Checks the string catalogue and the app's sources against each other.
final class LocalisationTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    private func catalogue() throws -> [String: [String: String]] {
        let data = try Data(contentsOf: root.appendingPathComponent("ShoesBall/Resources/Localizable.xcstrings"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: Any])
        var out: [String: [String: String]] = [:]
        for (key, value) in strings {
            let localizations = (value as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
            var entry: [String: String] = [:]
            for (language, body) in localizations {
                let unit = (body as? [String: Any])?["stringUnit"] as? [String: Any]
                entry[language] = unit?["value"] as? String
            }
            out[key] = entry
        }
        return out
    }

    private func appSources() throws -> [(name: String, text: String)] {
        let folder = root.appendingPathComponent("ShoesBall")
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        return try files.filter { $0.pathExtension == "swift" }.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    private func specifiers(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: "%(\\d+\\$)?(@|d|ld|lld|\\.\\d+f|f)")
        let range = NSRange(text.startIndex..., in: text)
        return pattern.matches(in: text, range: range).map { String(text[Range($0.range, in: text)!]) }.sorted()
    }

    func testEveryKeyHasBothLanguages() throws {
        let strings = try catalogue()
        XCTAssertGreaterThan(strings.count, 300)
        for (key, entry) in strings {
            for language in ["en", "pt-PT"] {
                let value = entry[language] ?? ""
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(key) has no \(language) text")
            }
        }
    }

    func testBothLanguagesTakeTheSameArguments() throws {
        for (key, entry) in try catalogue() {
            XCTAssertEqual(specifiers(entry["en"] ?? ""), specifiers(entry["pt-PT"] ?? ""), key)
            let tokens: (String) -> [String] = { text in
                text.components(separatedBy: "{").dropFirst().compactMap { $0.components(separatedBy: "}").first }.sorted()
            }
            XCTAssertEqual(tokens(entry["en"] ?? ""), tokens(entry["pt-PT"] ?? ""), key)
        }
    }

    func testPortugueseIsFromPortugal() throws {
        // Whole words only: "time" must not trip on "tempo", nor "gol" on "golo".
        let banned = ["tela", "time", "times", "goleiro", "goleiros", "escanteio", "impedimento", "gol", "gols", "torcida", "usuário", "usuários",
                      "salvar", "salvo", "chute", "chutar", "gramado", "treinamento", "esporte", "arquivo", "celular"]
        for (key, entry) in try catalogue() {
            let text = (entry["pt-PT"] ?? "").lowercased()
            let words = Set(text.components(separatedBy: CharacterSet.letters.inverted))
            for word in banned {
                XCTAssertFalse(words.contains(word), "\(key): \"\(word)\" is not European Portuguese")
            }
        }
    }

    func testNoTextUsesTheEmDash() throws {
        for (key, entry) in try catalogue() {
            for (language, value) in entry {
                XCTAssertFalse(value.contains("\u{2014}"), "\(key) (\(language))")
            }
        }
    }

    func testCommentaryHasAtLeastTwoHundredAndFiftyLines() throws {
        let strings = try catalogue()
        XCTAssertGreaterThanOrEqual(strings.keys.filter { $0.hasPrefix("c.") }.count, 250)
    }

    func testKeysUsedInTheAppExist() throws {
        let strings = try catalogue()
        let pattern = try NSRegularExpression(pattern: "\\.t\\(\"([A-Za-z0-9_.]+)\"")
        var checked = 0
        for file in try appSources() {
            let range = NSRange(file.text.startIndex..., in: file.text)
            for match in pattern.matches(in: file.text, range: range) {
                let key = String(file.text[Range(match.range(at: 1), in: file.text)!])
                // A key ending in a dot is a prefix completed at run time.
                guard !key.hasSuffix(".") else { continue }
                checked += 1
                XCTAssertNotNil(strings[key], "\(file.name) uses \"\(key)\", which is not in the catalogue")
            }
        }
        XCTAssertGreaterThan(checked, 100)
    }

    func testScreensDoNotCarryTextOfTheirOwn() throws {
        // Text built from a literal with words in it would bypass the catalogue. `verbatim:` is for names, numbers and the credits.
        let pattern = try NSRegularExpression(pattern: "(Text|Button|Label|Toggle|Picker)\\(\"([^\"]*[A-Za-z]{2,}[^\"]*)\"")
        for file in try appSources() {
            let range = NSRange(file.text.startIndex..., in: file.text)
            for match in pattern.matches(in: file.text, range: range) {
                let literal = String(file.text[Range(match.range(at: 2), in: file.text)!])
                // Interpolations of values are not text.
                let stripped = literal.replacingOccurrences(of: "\\\\\\([^)]*\\)", with: "", options: .regularExpression)
                let letters = stripped.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
                XCTAssertLessThan(letters, 2, "\(file.name): \"\(literal)\" should come from the string catalogue")
            }
        }
    }

    func testEveryCommentaryVariantTheGameCanAskForExists() throws {
        let strings = try catalogue()
        // Mirrors MatchCommentator.counts, which lives in the app target.
        let source = try String(contentsOf: root.appendingPathComponent("ShoesBall/HUD/MatchCommentator.swift"), encoding: .utf8)
        let pattern = try NSRegularExpression(pattern: "\"([A-Za-z]+)\": (\\d+)")
        let range = NSRange(source.startIndex..., in: source)
        var total = 0
        for match in pattern.matches(in: source, range: range) {
            let category = String(source[Range(match.range(at: 1), in: source)!])
            let count = Int(source[Range(match.range(at: 2), in: source)!]) ?? 0
            for n in 1...max(1, count) {
                total += 1
                XCTAssertNotNil(strings["c.\(category).\(n)"], "c.\(category).\(n)")
            }
        }
        XCTAssertGreaterThanOrEqual(total, 250)
    }
}
