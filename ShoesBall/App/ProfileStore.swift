import Foundation
import Observation

/// Something earned that the menus announce in passing.
struct Toast: Identifiable, Hashable {
    enum Kind { case achievement, boot, bootLevel, record }
    let id = UUID()
    var kind: Kind
    var title: String
    var detail: String

    var icon: String {
        switch kind {
        case .achievement: return "medal.fill"
        case .boot: return "shoe.2.fill"
        case .bootLevel: return "arrow.up.circle.fill"
        case .record: return "chart.bar.fill"
        }
    }
}

/// The profile that outlives every mode: boots, records, achievements, drill medals, edits to clubs and players.
@Observable
final class ProfileStore {
    private(set) var profile = Profile()
    /// A profile file exists but could not be read. It is left alone on disk; nothing is written over it until the user resets.
    private(set) var unreadable = false
    /// Waiting to be shown, oldest first.
    var toasts: [Toast] = []

    private let saves: SaveStore
    private let language: LanguageManager

    init(saves: SaveStore, language: LanguageManager) {
        self.saves = saves
        self.language = language
        switch saves.load(Profile.self, kind: Profile.saveKind, slot: 0) {
        case .loaded(let stored, _), .recoveredFromBackup(let stored, _): profile = stored
        case .unreadable: unreadable = true
        case .missing: break
        }
    }

    /// Changes the profile, saves it and queues an announcement for whatever the change earned.
    @discardableResult
    func update(_ change: (inout Profile) -> ProfileUpdate) -> ProfileUpdate {
        // On a copy, so that a change may read the profile it is changing without overlapping the write.
        var draft = profile
        let result = change(&draft)
        profile = draft
        save()
        announce(result)
        return result
    }

    func mutate(_ change: (inout Profile) -> Void) {
        var draft = profile
        change(&draft)
        profile = draft
        save()
    }

    func reset() {
        profile = Profile()
        unreadable = false
        toasts.removeAll()
        try? saves.delete(kind: Profile.saveKind, slot: 0)
    }

    /// Puts back a profile taken from an exported file.
    func replace(with imported: Profile) {
        profile = imported
        unreadable = false
        save()
    }

    private func save() {
        guard !unreadable else { return }
        try? saves.save(profile, kind: Profile.saveKind, slot: 0)
    }

    private func announce(_ update: ProfileUpdate) {
        for id in update.newAchievements {
            guard let definition = AchievementCatalog.all.first(where: { $0.id == id }) else { continue }
            toasts.append(Toast(kind: .achievement, title: language.t("toast.achievement"), detail: language.t(definition.titleKey)))
        }
        for id in update.newBoots {
            guard let boot = BootCatalog.all.first(where: { $0.id == id }) else { continue }
            toasts.append(Toast(kind: .boot, title: language.t("toast.boot"), detail: boot.name))
        }
        for level in update.bootLevelUps {
            guard let boot = BootCatalog.all.first(where: { $0.id == level.bootID }) else { continue }
            toasts.append(Toast(kind: .bootLevel, title: language.t("toast.bootLevel", level.level), detail: boot.name))
        }
        for record in update.brokenRecords {
            toasts.append(Toast(kind: .record, title: language.t("toast.record"), detail: language.t(record.key)))
        }
    }
}
