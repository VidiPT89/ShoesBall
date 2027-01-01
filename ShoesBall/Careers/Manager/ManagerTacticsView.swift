import SwiftUI

/// A 0...100 tactical setting. The career is only changed when the thumb is let go, not on every step of the drag.
private struct TacticSlider: View {
    let title: String
    let low: String
    let high: String
    let value: Int
    let onCommit: (Int) -> Void
    @State private var draft = 50.0
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(Tokens.body(.subheadline, weight: .semibold)).foregroundStyle(Tokens.text)
                Spacer(minLength: 0)
                Text(verbatim: "\(Int(draft))").font(Tokens.number(.subheadline, weight: .bold)).foregroundStyle(Tokens.text)
            }
            Slider(value: $draft, in: 0...100, step: 5) { moving in
                editing = moving
                if !moving { commit() }
            }
            .tint(Tokens.orange)
            .frame(minHeight: 44)
            .accessibilityLabel(title)
            HStack {
                Text(low)
                Spacer(minLength: 0)
                Text(high)
            }
            .font(Tokens.body(.caption2))
            .foregroundStyle(Tokens.textSecondary)
        }
        .onAppear { draft = Double(value) }
        .onChange(of: value) { _, new in
            if !editing { draft = Double(new) }
        }
        // Keyboard and accessibility adjustments move the value without a drag.
        .onChange(of: draft) { _, _ in
            if !editing { commit() }
        }
    }

    private func commit() {
        if Int(draft) != value { onCommit(Int(draft)) }
    }
}

/// The three game plans: who plays, in what shape and how.
struct ManagerTacticsView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    @State private var width: CGFloat = 800
    /// The player being dragged off the pitch drawing, and how far he has been carried.
    @State private var drag: ChipDrag?
    /// Whoever the dragged player would change places with if he were let go now.
    @State private var dropTarget: Int?
    @State private var pitchFrame = CGRect.zero
    @State private var rowFrames: [Int: CGRect] = [:]

    private struct ChipDrag: Equatable {
        var id: Int
        var offset: CGSize
    }

    private static let board = "mgr.tactics.board"

    private var career: ManagerCareer { session.career }
    private var index: Int { clamp(session.editingPlan, 0, max(0, career.plans.count - 1)) }

    var body: some View {
        if career.plans.indices.contains(index) {
            let plan = career.plans[index]
            let byID = Dictionary(uniqueKeysWithValues: career.squad.map { ($0.id, $0) })
            ManagerPage {
                planBar(plan)
                // Side by side where there is room; one column in a narrow window.
                let layout = width >= 680 ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Space.l)) : AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.l))
                layout {
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        pitch(plan, byID: byID)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ManagerTacticsView.board)) } action: { pitchFrame = $0 }
                        Label(lang.t("mgr.tactics.dragHint"), systemImage: "hand.draw.fill")
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        selectionCard(plan, byID: byID)
                        list(title: lang.t("team.bench"), ids: plan.bench, byID: byID, emptySeats: SquadPicker.benchSize - plan.bench.count)
                        let used = Set(plan.lineup + plan.bench)
                        list(title: lang.t("mgr.tactics.reserves"), ids: career.squad.map(\.id).filter { !used.contains($0) }, byID: byID, emptySeats: 0)
                    }
                    .frame(maxWidth: 360)
                    .coordinateSpace(name: ManagerTacticsView.board)
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        formationCard(plan)
                        shapeCard(plan)
                        setPiecesCard(plan, byID: byID)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }

    // MARK: Plans

    private func planBar(_ plan: GamePlan) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(spacing: Tokens.Space.s) {
                ForEach(career.plans.indices, id: \.self) { i in
                    let editing = i == index, active = i == career.activePlan
                    Button {
                        model.audio.play(.uiToggle)
                        session.editingPlan = i
                        session.tacticSelection = nil
                    } label: {
                        VStack(spacing: 1) {
                            Text(verbatim: lang.planName(career.plans[i]))
                                .font(Tokens.body(.subheadline, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Label(lang.t(active ? "mgr.tactics.inUse" : "mgr.tactics.spare"), systemImage: active ? "checkmark.seal.fill" : "seal")
                                .font(Tokens.body(.caption2, weight: .semibold))
                        }
                        .foregroundStyle(editing ? Tokens.onAccent : Tokens.text)
                        .padding(.horizontal, Tokens.Space.m)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background {
                            if editing {
                                RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(Tokens.brandGradient)
                            } else {
                                RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(Tokens.surface)
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(Tokens.stroke))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(editing ? .isSelected : [])
                    .accessibilityIdentifier("mgr.tactics.plan.\(i)")
                }
            }
            HStack(spacing: Tokens.Space.s) {
                TextField(lang.t(plan.nameKey), text: Binding(get: { plan.customName ?? "" }, set: { name in
                    session.change { $0.renamePlan(index, to: name) }
                }))
                .textFieldStyle(.plain)
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(Tokens.text)
                .padding(.horizontal, Tokens.Space.m)
                .frame(maxWidth: 260, minHeight: 44)
                .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                .autocorrectionDisabled()
                .accessibilityLabel(lang.t("mgr.tactics.rename"))
                .accessibilityIdentifier("mgr.tactics.rename")
                Spacer(minLength: 0)
                Button {
                    model.audio.play(.uiTap)
                    session.tacticSelection = nil
                    session.change { $0.autoPickLineup(plan: index) }
                } label: {
                    Label(lang.t("mgr.tactics.autoPick"), systemImage: "wand.and.stars")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.tactics.autoPick")
                Button {
                    model.audio.play(.uiConfirm)
                    session.change { $0.setActivePlan(index) }
                } label: {
                    Label(lang.t("mgr.tactics.use"), systemImage: "checkmark.seal.fill")
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .disabled(index == career.activePlan)
                .accessibilityIdentifier("mgr.tactics.use")
            }
        }
    }

    // MARK: Line-up

    private func tap(_ id: Int, plan: GamePlan) {
        model.haptics.play(.selection)
        guard let selected = session.tacticSelection else {
            session.tacticSelection = id
            return
        }
        session.tacticSelection = nil
        guard selected != id else { return }
        var lineup = plan.lineup, bench = plan.bench
        let first = (lineup.firstIndex(of: selected), bench.firstIndex(of: selected))
        let second = (lineup.firstIndex(of: id), bench.firstIndex(of: id))
        // Each takes the other's place. One who was in neither list drops out of the match-day squad.
        if let i = first.0 { lineup[i] = id } else if let i = first.1 { bench[i] = id }
        if let i = second.0 { lineup[i] = selected } else if let i = second.1 { bench[i] = selected }
        model.audio.play(.uiToggle)
        session.change { $0.setLineup(lineup, bench: bench, plan: index) }
    }

    /// Who is under a point of the board: a starter on the drawing, or a player in the lists below it.
    private func player(at point: CGPoint, plan: GamePlan, except id: Int) -> Int? {
        let slots = plan.tactic.formation.slots
        for i in plan.lineup.indices where i < slots.count && plan.lineup[i] != id {
            let centre = CGPoint(x: pitchFrame.minX + pitchFrame.width * (0.5 - slots[i].side * 0.44),
                                 y: pitchFrame.minY + pitchFrame.height * (0.93 - slots[i].depth * 1.08))
            if hypot(point.x - centre.x, point.y - centre.y) < 32 { return plan.lineup[i] }
        }
        let starters = Set(plan.lineup)
        return rowFrames.first { !starters.contains($0.key) && $0.value.contains(point) }?.key
    }

    /// Carrying a starter onto another player swaps the two, exactly as tapping one and then the other does.
    /// The gesture starts at the first touch, so the page behind does not scroll away with the player; a touch
    /// that goes nowhere is a tap.
    private func chipDrag(_ id: Int, plan: GamePlan) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(ManagerTacticsView.board))
            .onChanged { value in
                guard drag?.id == id || hypot(value.translation.width, value.translation.height) > 8 else { return }
                if drag?.id != id { model.haptics.play(.selection) }
                drag = ChipDrag(id: id, offset: value.translation)
                dropTarget = player(at: value.location, plan: plan, except: id)
            }
            .onEnded { value in
                guard drag?.id == id else {
                    tap(id, plan: plan)
                    return
                }
                let target = player(at: value.location, plan: plan, except: id)
                withAnimation(Tokens.snappy) {
                    drag = nil
                    dropTarget = nil
                }
                guard let target else { return }
                session.tacticSelection = id
                tap(target, plan: plan)
            }
    }

    /// Puts the selected player into a place nobody holds: the next free slot of the eleven, or a free seat on the bench.
    private func fill(lineup toLineup: Bool, plan: GamePlan) {
        guard let selected = session.tacticSelection else { return }
        session.tacticSelection = nil
        var lineup = plan.lineup, bench = plan.bench
        if toLineup {
            guard !lineup.contains(selected), lineup.count < 11 else { return }
            bench.removeAll { $0 == selected }
            lineup.append(selected)
        } else {
            guard !bench.contains(selected), !lineup.contains(selected), bench.count < SquadPicker.benchSize else { return }
            bench.append(selected)
        }
        model.audio.play(.uiToggle)
        session.change { $0.setLineup(lineup, bench: bench, plan: index) }
    }

    private func pitch(_ plan: GamePlan, byID: [Int: Player]) -> some View {
        let slots = plan.tactic.formation.slots
        return GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(LinearGradient(colors: [Tokens.pitch, Tokens.pitchDeep], startPoint: .top, endPoint: .bottom))
                Path { path in
                    path.addRect(CGRect(x: w * 0.04, y: h * 0.03, width: w * 0.92, height: h * 0.94))
                    path.move(to: CGPoint(x: w * 0.04, y: h * 0.5))
                    path.addLine(to: CGPoint(x: w * 0.96, y: h * 0.5))
                    path.addEllipse(in: CGRect(x: w * 0.5 - w * 0.13, y: h * 0.5 - w * 0.13, width: w * 0.26, height: w * 0.26))
                    path.addRect(CGRect(x: w * 0.25, y: h * 0.83, width: w * 0.5, height: h * 0.14))
                    path.addRect(CGRect(x: w * 0.25, y: h * 0.03, width: w * 0.5, height: h * 0.14))
                }
                .stroke(Tokens.warmWhite.opacity(0.45), lineWidth: 1.5)
                ForEach(slots.indices, id: \.self) { i in
                    slotChip(i, slot: slots[i], plan: plan, byID: byID)
                        .zIndex(plan.lineup.indices.contains(i) && drag?.id == plan.lineup[i] ? 1 : 0)
                        .position(x: w * (0.5 - slots[i].side * 0.44), y: h * (0.93 - slots[i].depth * 1.08))
                }
            }
        }
        .aspectRatio(0.8, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("mgr.tactics.pitch")
    }

    @ViewBuilder
    private func slotChip(_ i: Int, slot: FormationSlot, plan: GamePlan, byID: [Int: Player]) -> some View {
        if plan.lineup.indices.contains(i), let p = byID[plan.lineup[i]] {
            let selected = session.tacticSelection == p.id || dropTarget == p.id
            let carried = drag?.id == p.id
            Button {
                tap(p.id, plan: plan)
            } label: {
                VStack(spacing: 1) {
                    ZStack {
                        Circle().fill(selected ? Tokens.amber : Tokens.warmWhite)
                        Text(verbatim: "\(p.overall(at: slot.position))")
                            .font(Tokens.number(.caption, weight: .heavy))
                            .foregroundStyle(Tokens.ink)
                        if !p.isAvailable {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Tokens.danger)
                                .offset(x: 13, y: -13)
                        }
                    }
                    .frame(width: 30, height: 30)
                    .overlay(Circle().strokeBorder(selected ? Tokens.ink : Tokens.ink.opacity(0.25), lineWidth: selected ? 2.5 : 1))
                    Text(verbatim: p.shirtName)
                        .font(Tokens.body(.caption2, weight: .bold))
                        .foregroundStyle(Tokens.warmWhite)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                        .background(Tokens.ink.opacity(0.55), in: Capsule())
                }
                .frame(width: 58, height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .scaleEffect(carried ? 1.2 : 1)
            .shadow(color: .black.opacity(carried ? 0.45 : 0), radius: 8, y: 6)
            .offset(carried ? (drag?.offset ?? .zero) : .zero)
            .highPriorityGesture(chipDrag(p.id, plan: plan))
            .accessibilityLabel("\(lang.position(slot.position)), \(p.fullName)")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("mgr.tactics.slot.\(i)")
        } else {
            Button {
                fill(lineup: true, plan: plan)
            } label: {
                VStack(spacing: 1) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Tokens.warmWhite)
                        .frame(width: 30, height: 30)
                        .overlay(Circle().strokeBorder(Tokens.warmWhite, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                    Text(lang.position(slot.position))
                        .font(Tokens.body(.caption2, weight: .bold))
                        .foregroundStyle(Tokens.warmWhite)
                }
                .frame(width: 58, height: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(lang.t("mgr.tactics.emptySlot", lang.position(slot.position)))
            .accessibilityIdentifier("mgr.tactics.slot.\(i)")
        }
    }

    @ViewBuilder
    private func selectionCard(_ plan: GamePlan, byID: [Int: Player]) -> some View {
        if let id = session.tacticSelection, let p = byID[id] {
            Card(padding: Tokens.Space.m) {
                VStack(alignment: .leading, spacing: Tokens.Space.s) {
                    HStack(spacing: Tokens.Space.s) {
                        PositionBadge(position: p.position)
                        Text(verbatim: p.fullName)
                            .font(Tokens.body(.subheadline, weight: .bold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        IconButton(icon: "person.text.rectangle", label: lang.t("mgr.tactics.openPlayer")) { session.sheet = .player(id) }
                    }
                    Text(lang.t("mgr.tactics.swapHint"))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let slot = plan.lineup.firstIndex(of: id) {
                        HStack {
                            Text(lang.t("mgr.tactics.instruction"))
                                .font(Tokens.body(.caption, weight: .semibold))
                                .foregroundStyle(Tokens.text)
                            Spacer(minLength: 0)
                            Picker("", selection: Binding(get: { plan.tactic.instruction(for: slot) }, set: { instruction in
                                var tactic = plan.tactic
                                if tactic.instructions.count < 11 {
                                    tactic.instructions += Array(repeating: .none, count: 11 - tactic.instructions.count)
                                }
                                tactic.instructions[slot] = instruction
                                session.change { $0.setTactic(tactic, plan: index) }
                            })) {
                                ForEach(PlayerInstruction.allCases, id: \.self) { Text(lang.t("mgr.instruction." + $0.rawValue)).tag($0) }
                            }
                            .labelsHidden()
                            .frame(minHeight: 44)
                            .accessibilityLabel(lang.t("mgr.tactics.instruction"))
                            .accessibilityIdentifier("mgr.tactics.instruction")
                        }
                    }
                }
            }
        } else {
            Text(lang.t("mgr.tactics.hint"))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func list(title: String, ids: [Int], byID: [Int: Player], emptySeats: Int) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            SectionHeader(text: title)
            ForEach(ids, id: \.self) { id in
                if let p = byID[id] {
                    let selected = session.tacticSelection == id || dropTarget == id
                    Button {
                        if let plan = career.plans.indices.contains(index) ? career.plans[index] : nil { tap(id, plan: plan) }
                    } label: {
                        HStack(spacing: Tokens.Space.s) {
                            PositionBadge(position: p.position)
                            Text(verbatim: p.fullName)
                                .font(Tokens.body(.caption, weight: .semibold))
                                .foregroundStyle(Tokens.text)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if !p.isAvailable {
                                Image(systemName: p.injuryDays > 0 ? "cross.case.fill" : "rectangle.portrait.fill")
                                    .font(.caption2)
                                    .foregroundStyle(Tokens.danger)
                                    .accessibilityLabel(p.injuryDays > 0 ? lang.t("mgr.squad.injured", p.injuryDays) : lang.t("mgr.squad.suspended", p.suspendedMatches))
                            }
                            Text(verbatim: "\(p.fitness)%")
                                .font(Tokens.number(.caption2, weight: .regular))
                                .foregroundStyle(CareerStyle.tone(p.fitness))
                            Text(verbatim: "\(p.overall)")
                                .font(Tokens.number(.caption, weight: .bold))
                                .foregroundStyle(Tokens.text)
                                .frame(width: 26, alignment: .trailing)
                        }
                        .padding(.horizontal, Tokens.Space.s)
                        .frame(minHeight: 44)
                        .background(selected ? Tokens.amber.opacity(0.22) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(selected ? Tokens.amber : Tokens.stroke))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ManagerTacticsView.board)) } action: { rowFrames[id] = $0 }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("mgr.tactics.player.\(id)")
                }
            }
            if emptySeats > 0, career.plans.indices.contains(index) {
                Button {
                    fill(lineup: false, plan: career.plans[index])
                } label: {
                    Label(lang.t("mgr.tactics.emptySeat", emptySeats), systemImage: "plus.circle")
                        .font(Tokens.body(.caption, weight: .semibold))
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(session.tacticSelection == nil)
                .accessibilityIdentifier("mgr.tactics.benchSeat")
            }
        }
    }

    // MARK: Shape

    private func update(_ plan: GamePlan, _ body: (inout Tactic) -> Void) {
        var tactic = plan.tactic
        body(&tactic)
        session.change { $0.setTactic(tactic, plan: index) }
    }

    private func formationCard(_ plan: GamePlan) -> some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                SectionHeader(text: lang.t("tactic.formation"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: Tokens.Space.xs)], spacing: Tokens.Space.xs) {
                    ForEach(Formation.allCases, id: \.self) { formation in
                        let selected = formation == plan.tactic.formation
                        Button {
                            guard !selected else { return }
                            model.audio.play(.uiToggle)
                            session.tacticSelection = nil
                            update(plan) { $0.formation = formation }
                        } label: {
                            Text(verbatim: formation.label)
                                .font(Tokens.number(.subheadline, weight: .bold))
                                .foregroundStyle(selected ? Tokens.onAccent : Tokens.text)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background {
                                    if selected { Capsule().fill(Tokens.brandGradient) } else { Capsule().fill(Tokens.surfaceStrong) }
                                }
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("mgr.tactics.formation.\(formation.rawValue)")
                    }
                }
            }
        }
    }

    private func shapeCard(_ plan: GamePlan) -> some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("tactic.mentality"))
                ScrollView(.horizontal, showsIndicators: false) {
                    ChoiceBar(options: Mentality.allCases.map { ($0, lang.t("mentality.\($0.rawValue)")) },
                              selection: Binding(get: { plan.tactic.mentality }, set: { mentality in update(plan) { $0.mentality = mentality } }),
                              identifier: "mgr.tactics.mentality")
                }
                TacticSlider(title: lang.t("mgr.tactics.width"), low: lang.t("mgr.tactics.width.low"), high: lang.t("mgr.tactics.width.high"),
                             value: plan.tactic.width) { value in update(plan) { $0.width = value } }
                TacticSlider(title: lang.t("mgr.tactics.line"), low: lang.t("mgr.tactics.line.low"), high: lang.t("mgr.tactics.line.high"),
                             value: plan.tactic.lineDepth) { value in update(plan) { $0.lineDepth = value } }
                TacticSlider(title: lang.t("mgr.tactics.pressing"), low: lang.t("mgr.tactics.pressing.low"), high: lang.t("mgr.tactics.pressing.high"),
                             value: plan.tactic.pressing) { value in update(plan) { $0.pressing = value } }
                TacticSlider(title: lang.t("mgr.tactics.tempo"), low: lang.t("mgr.tactics.tempo.low"), high: lang.t("mgr.tactics.tempo.high"),
                             value: plan.tactic.tempo) { value in update(plan) { $0.tempo = value } }
            }
            // A slider keeps its own draft; a new plan needs new sliders.
            .id(index)
        }
    }

    // MARK: Set pieces

    private func setPiecesCard(_ plan: GamePlan, byID: [Int: Player]) -> some View {
        let eleven = plan.lineup.compactMap { byID[$0] }
        let effective = career.effectiveSetPieceTakers
        let rows: [(String, WritableKeyPath<SetPieceTakers, Int>)] = [
            ("mgr.tactics.captain", \.captain), ("mgr.tactics.penalties", \.penalties), ("mgr.tactics.freeKicks", \.freeKicks),
            ("mgr.tactics.cornersLeft", \.cornersLeft), ("mgr.tactics.cornersRight", \.cornersRight),
        ]
        return Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(text: lang.t("mgr.tactics.setPieces"))
                ForEach(rows, id: \.0) { row in
                    let stored = career.setPieces[keyPath: row.1]
                    let chosen = eleven.contains { $0.id == stored } ? stored : -1
                    let automatic = byID[effective[keyPath: row.1]]?.fullName
                    SettingRow(title: lang.t(row.0), detail: chosen < 0 ? automatic.map { lang.t("mgr.tactics.auto.now", $0) } : nil) {
                        Picker("", selection: Binding(get: { chosen }, set: { id in
                            var takers = career.setPieces
                            takers[keyPath: row.1] = id
                            session.change { $0.setSetPieceTakers(takers) }
                        })) {
                            Text(lang.t("mgr.tactics.auto")).tag(-1)
                            ForEach(eleven) { Text(verbatim: $0.fullName).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(minHeight: 44)
                        .accessibilityLabel(lang.t(row.0))
                    }
                }
            }
        }
        .accessibilityIdentifier("mgr.tactics.setPieces")
    }
}
