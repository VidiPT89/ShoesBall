import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// An exported save: JSON under the game's own extension.
    static let shoesBallSave = UTType(exportedAs: "dev.ividi.ShoesBall.save", conformingTo: .json)
}

/// A save handed to the system's file exporter.
struct SaveDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.shoesBallSave, .json]
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// The Data section of the settings: every save can be exported to a file and put back from one,
/// and everything can be wiped after a confirmation.
struct SettingsDataView: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings

    private struct Row: Identifiable, Hashable {
        var kind: String
        var slot: Int
        var id: String { "\(kind)-\(slot)" }
    }

    @State private var summaries: [SlotSummary] = []
    @State private var exporting: SaveDocument?
    @State private var exportName = ""
    @State private var showExporter = false
    @State private var importTarget: Row?
    @State private var showImporter = false
    @State private var notice: String?
    @State private var confirmReset = false
    @State private var confirmSettings = false

    var body: some View {
        SectionHeader(text: lang.t("settings.section.data"))
        Text(lang.t("data.intro"))
            .font(Tokens.body(.footnote))
            .foregroundStyle(Tokens.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, Tokens.Space.s)
        ForEach(summaries) { summary in
            row(summary)
            Divider().overlay(Tokens.stroke)
        }
        if let notice {
            Text(notice)
                .font(Tokens.body(.footnote, weight: .semibold))
                .foregroundStyle(Tokens.accent)
                .padding(.vertical, Tokens.Space.s)
                .accessibilityIdentifier("data.notice")
        }
        SettingRow(title: lang.t("data.resetSettings"), detail: lang.t("data.resetSettings.detail")) {
            Button(lang.t("data.reset")) { confirmSettings = true }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("data.resetSettings")
        }
        .confirmationDialog(lang.t("data.resetSettings.confirm"), isPresented: $confirmSettings, titleVisibility: .visible) {
            Button(lang.t("data.reset"), role: .destructive) { resetSettings() }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("data.resetAll"), detail: lang.t("data.resetAll.detail")) {
            Button(lang.t("data.erase")) { confirmReset = true }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("data.resetAll")
        }
        .confirmationDialog(lang.t("data.resetAll.confirm"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(lang.t("data.erase"), role: .destructive) { eraseEverything() }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
        .onAppear(perform: refresh)
        .fileExporter(isPresented: $showExporter, document: exporting, contentType: .shoesBallSave, defaultFilename: exportName) { result in
            if case .success = result { notice = lang.t("data.exported") }
            exporting = nil
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.shoesBallSave, .json]) { result in
            if case .success(let file) = result, let target = importTarget { importSave(from: file, into: target) }
            importTarget = nil
        }
    }

    private func title(_ summary: SlotSummary) -> String {
        switch summary.kind {
        case Profile.saveKind: return lang.t("data.profile")
        case ManagerCareer.saveKind: return lang.t("data.manager", summary.slot + 1)
        default: return lang.t("data.player", summary.slot + 1)
        }
    }

    private func detail(_ summary: SlotSummary) -> String {
        switch summary.state {
        case .empty: return lang.t("data.empty")
        case .unreadable: return lang.t("data.unreadable")
        case .ready(let header), .recoverable(let header):
            return lang.t("data.savedAt", header.savedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(lang.locale)))
        }
    }

    private func row(_ summary: SlotSummary) -> some View {
        var ready = false
        if case .ready = summary.state { ready = true }
        return SettingRow(title: title(summary), detail: detail(summary)) {
            HStack(spacing: Tokens.Space.s) {
                Button(lang.t("data.export")) { export(summary) }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.45)
                    .accessibilityIdentifier("data.export.\(summary.id)")
                Button(lang.t("data.import")) {
                    importTarget = Row(kind: summary.kind, slot: summary.slot)
                    showImporter = true
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("data.import.\(summary.id)")
            }
        }
    }

    /// Reading the envelopes means parsing whole careers, so it happens away from the main thread.
    private func refresh() {
        let saves = model.saves
        Task {
            summaries = await Task.detached(priority: .userInitiated) {
                [saves.summaries(kind: Profile.saveKind)[0]] + saves.summaries(kind: ManagerCareer.saveKind)
                    + saves.summaries(kind: PlayerCareer.saveKind)
            }.value
        }
    }

    /// The lists the career screens and the main menu keep of the saves have to see the change as well.
    private func refreshCareerLists() {
        model.playerSlots.refresh()
        Task { await model.managerShelf.refresh() }
    }

    private func export(_ summary: SlotSummary) {
        guard let data = try? Data(contentsOf: model.saves.url(kind: summary.kind, slot: summary.slot)) else {
            notice = lang.t("data.failed")
            return
        }
        exporting = SaveDocument(data: data)
        exportName = "ShoesBall-\(summary.kind)-\(summary.slot + 1)"
        showExporter = true
    }

    /// A file of the wrong kind, from a newer version or damaged is refused and nothing on disk changes.
    private func importSave(from file: URL, into target: Row) {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        // A career still open in memory would write itself back over the imported one.
        model.closeCareers()
        do {
            switch target.kind {
            case Profile.saveKind:
                let profile = try model.saves.importSave(Profile.self, from: file, kind: target.kind, slot: 0)
                model.profile.replace(with: profile)
                model.refreshWorld()
            case ManagerCareer.saveKind:
                try model.saves.importSave(ManagerCareer.self, from: file, kind: target.kind, slot: target.slot)
                model.clearInterruptedMatch { $0 == .manager(slot: target.slot) }
            default:
                try model.saves.importSave(PlayerCareer.self, from: file, kind: target.kind, slot: target.slot)
                model.clearInterruptedMatch { $0 == .player(slot: target.slot) }
            }
            refreshCareerLists()
            notice = lang.t("data.imported")
        } catch SaveError.wrongKind(_) {
            notice = lang.t("data.wrongKind")
        } catch SaveError.newerVersion(_) {
            notice = lang.t("data.newer")
        } catch {
            notice = lang.t("data.failed")
        }
        refresh()
    }

    private func resetSettings() {
        // Language and appearance stay: resetting the controls should not change what the screen looks like.
        var fresh = SettingsData()
        fresh.language = settings.data.language
        fresh.appearance = settings.data.appearance
        settings.data = fresh
        model.applySettings()
        notice = lang.t("data.resetSettings.done")
    }

    private func eraseEverything() {
        model.closeCareers()
        for kind in [ManagerCareer.saveKind, PlayerCareer.saveKind] {
            for slot in 0..<SaveStore.slotCount { try? model.saves.delete(kind: kind, slot: slot) }
        }
        model.profile.reset()
        model.competitions.discard()
        model.clearInterruptedMatch()
        model.refreshWorld()
        refresh()
        refreshCareerLists()
        notice = lang.t("data.resetAll.done")
    }
}
