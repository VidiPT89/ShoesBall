import Foundation

/// Where the days of a season fall on a real calendar, so that the interface can show dates.
enum CareerCalendar {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// Day 0 is the first Monday of August: league rounds then fall on Saturdays and cups in midweek.
    static func date(year: Int, day: Int) -> Date {
        let calendar = self.calendar
        let first = calendar.date(from: DateComponents(year: year, month: 8, day: 1)) ?? Date(timeIntervalSince1970: 0)
        let weekday = calendar.component(.weekday, from: first)
        let toMonday = (9 - weekday) % 7
        return calendar.date(byAdding: .day, value: toMonday + day, to: first) ?? first
    }
}

extension LanguageManager {
    /// Money in a compact form for the language in use: 1.25M, 350K.
    func money(_ amount: Int) -> String {
        let value = abs(amount)
        func number(_ v: Double, digits: Int) -> String {
            v.formatted(.number.precision(.fractionLength(0...digits)).locale(locale))
        }
        let text: String
        if value >= 999_500 {
            text = t("mgr.money.millions", number(Double(value) / 1_000_000, digits: 2))
        } else if value >= 1_000 {
            text = t("mgr.money.thousands", number(Double(value) / 1_000, digits: value < 10_000 ? 1 : 0))
        } else {
            text = t("mgr.money.units", number(Double(value), digits: 0))
        }
        return amount < 0 ? "-" + text : text
    }

    func weeklyWage(_ amount: Int) -> String {
        t("mgr.perWeek", money(amount))
    }

    /// A sentence of the career, with its arguments put in and the amounts of money formatted.
    func career(_ key: String, _ arguments: [String] = []) -> String {
        guard !key.isEmpty else { return "" }
        var shown = CareerText.display(arguments) { money($0) }
        // A sentence never asks for more than a handful of values; padding keeps a short list from being read past its end.
        shown += Array(repeating: "", count: 8)
        return String(format: t(key), locale: locale, arguments: shown)
    }

    func career(_ text: LocalisedText) -> String {
        career(text.key, text.arguments)
    }

    func position(_ position: Position) -> String {
        t("pos." + position.rawValue)
    }

    /// A day of a season as a date, for example "Sat 8 Aug".
    func seasonDate(year: Int, day: Int) -> String {
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: CareerCalendar.calendar, timeZone: .gmt)
            .weekday(.abbreviated).day().month(.abbreviated)
        return CareerCalendar.date(year: year, day: day).formatted(style)
    }

    /// When a save was written, in the app's language.
    func savedDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale))
    }

    /// A season is named after the two years it spans.
    func seasonName(_ year: Int) -> String {
        "\(year)/\(String(format: "%02d", (year + 1) % 100))"
    }

    func range(_ band: ClosedRange<Int>?) -> String {
        guard let band else { return "?" }
        return band.lowerBound == band.upperBound ? "\(band.lowerBound)" : "\(band.lowerBound)-\(band.upperBound)"
    }
}
