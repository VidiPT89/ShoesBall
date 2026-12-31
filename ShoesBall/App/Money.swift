import Foundation

/// Sums of money written short, the way the game shows them everywhere: 350K, 1.25M.
enum Money {
    static func compact(_ amount: Int, locale: Locale) -> String {
        let value = Double(abs(amount))
        let sign = amount < 0 ? "-" : ""
        func number(_ x: Double, digits: Int) -> String {
            x.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
        }
        switch value {
        case 1_000_000...: return sign + number(value / 1_000_000, digits: 2) + "M"
        case 1_000...: return sign + number(value / 1_000, digits: 0) + "K"
        default: return sign + number(value, digits: 0)
        }
    }
}
