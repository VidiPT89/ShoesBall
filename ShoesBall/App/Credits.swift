import Foundation

/// The author's credits. They are shown exactly like this in every language.
enum Credits {
    static let developer = "Developed by David Arsénio Martins"
    static let site = "https://ividi.dev/"
    static let github = "https://github.com/VidiPT89/"
    static let appName = "ShoesBall"

    static var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
