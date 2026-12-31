import Foundation

/// The manager's file on one of the squad's players.
struct PlayerNote: Codable, Hashable {
    /// Minutes played for the club this season.
    var minutes = 0.0
    /// Share of the recent matches the player took part in, 0...1, weighted towards the latest.
    var share = 0.3
    /// Day (see `ManagerCareer.today`) each kind of talk was last had on, by topic.
    var lastTalk: [String: Int] = [:]
    /// Day by which a promise of more minutes is judged, -1 when there is none.
    var promiseDeadline = -1
    var minutesAtPromise = 0.0
    var wantsToLeave = false
    /// Weeks in a row the player has had less football than the role promised.
    var weeksUnhappy = 0

    init(share: Double = 0.3) {
        self.share = share
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        minutes = try c.value(.minutes, 0)
        share = try c.value(.share, 0.3)
        lastTalk = try c.value(.lastTalk, [:])
        promiseDeadline = try c.value(.promiseDeadline, -1)
        minutesAtPromise = try c.value(.minutesAtPromise, 0)
        wantsToLeave = try c.value(.wantsToLeave, false)
        weeksUnhappy = try c.value(.weeksUnhappy, 0)
    }

    /// Share of the team's minutes each role was promised.
    static func expectedShare(for role: SquadRole) -> Double {
        switch role {
        case .starter: return 0.6
        case .rotation: return 0.22
        case .prospect: return 0.04
        }
    }
}

enum TalkTopic: String, Codable, CaseIterable {
    case praise, criticise, promiseMinutes, askToStay
}

struct TalkOutcome: Hashable {
    var text: LocalisedText
    var moraleChange: Int
    /// True when the player took it the way the manager hoped.
    var wentWell: Bool
}

extension ManagerCareer {
    static let talkCooldownDays = 14
    static let promiseDays = 35
    static let promiseMinutes = 180.0

    /// Days until this talk can be had again with this player, 0 when it can be had today.
    func talkCooldown(with playerID: Int, topic: TalkTopic) -> Int {
        guard let last = note(for: playerID).lastTalk[topic.rawValue] else { return 0 }
        return max(0, last + ManagerCareer.talkCooldownDays - today)
    }

    /// A one-to-one conversation. Returns nil when the player is not in the squad or the talk is still on cooldown.
    @discardableResult
    mutating func talk(to playerID: Int, topic: TalkTopic) -> TalkOutcome? {
        guard status == .employed, let p = world.player(playerID), p.clubID == clubID,
              talkCooldown(with: playerID, topic: topic) == 0 else { return nil }
        var note = self.note(for: playerID)
        note.lastTalk[topic.rawValue] = today
        let name = [p.fullName]
        let calm = p.personality.temperament
        var morale = 0
        var form = 0
        let key: String
        var good = true

        switch topic {
        case .praise:
            if p.form >= 55 {
                morale = 4 + (calm >= 12 ? 2 : 0)
                key = "mc.talk.praise.deserved"
            } else if p.form >= 40 {
                morale = 2
                key = "mc.talk.praise.polite"
            } else {
                // Praise after poor displays sounds hollow.
                morale = p.personality.ambition >= 13 ? -2 : 0
                key = "mc.talk.praise.hollow"
                good = false
            }
        case .criticise:
            if p.form < 45 {
                if calm >= 10 {
                    morale = -1
                    form = 6
                    key = "mc.talk.criticise.accepted"
                } else {
                    morale = -6
                    key = "mc.talk.criticise.sulks"
                    good = false
                }
            } else if p.form < 60 {
                morale = calm >= 14 ? -2 : -5
                key = "mc.talk.criticise.harsh"
                good = false
            } else {
                morale = -9
                key = "mc.talk.criticise.unfair"
                good = false
            }
        case .promiseMinutes:
            if note.promiseDeadline >= 0 {
                key = "mc.talk.promise.already"
                good = false
            } else if !p.isAvailable && p.injuryDays > ManagerCareer.promiseDays {
                key = "mc.talk.promise.injured"
                good = false
            } else {
                note.promiseDeadline = today + ManagerCareer.promiseDays
                note.minutesAtPromise = note.minutes
                note.weeksUnhappy = 0
                morale = 8
                key = "mc.talk.promise.accepted"
            }
        case .askToStay:
            if !note.wantsToLeave && !p.transferListed {
                morale = 1
                key = "mc.talk.stay.settled"
            } else {
                var chance = 0.3 + Double(p.personality.loyalty) * 0.03 + Double(p.morale - 50) * 0.004
                if p.personality.ambition >= 14 && club.reputation < 60 { chance -= 0.2 }
                if random.chance(clamp(chance, 0.05, 0.9)) {
                    note.wantsToLeave = false
                    note.weeksUnhappy = 0
                    morale = 7
                    key = "mc.talk.stay.agrees"
                } else {
                    morale = -4
                    key = "mc.talk.stay.refuses"
                    good = false
                }
            }
        }

        notes[playerID] = note
        world.updatePlayer(playerID) {
            $0.morale = clamp($0.morale + morale, 0, 100)
            $0.form = clamp($0.form + form, 0, 100)
        }
        return TalkOutcome(text: LocalisedText(key, name), moraleChange: morale, wentWell: good)
    }

    /// Changes the role a player has been promised. A step down is taken badly, a step up well.
    mutating func setRole(_ role: SquadRole, for playerID: Int) {
        guard let p = world.player(playerID), p.clubID == clubID, p.role != role else { return }
        func rank(_ r: SquadRole) -> Int { r == .starter ? 2 : (r == .rotation ? 1 : 0) }
        let step = rank(role) - rank(p.role)
        world.updatePlayer(playerID) {
            $0.role = role
            $0.morale = clamp($0.morale + (step > 0 ? 4 * step : 6 * step), 0, 100)
        }
    }

    /// Once a week: players compare the football they get with the role they were promised.
    mutating func runSquadWeek() {
        guard record.played >= 4 else { return }
        for p in squad where p.loanedFromClubID < 0 {
            var note = self.note(for: p.id)
            var change = 0
            if p.isAvailable {
                let expected = PlayerNote.expectedShare(for: p.role)
                if note.share < expected * 0.55 {
                    note.weeksUnhappy += 1
                    change = p.personality.ambition >= 13 ? -3 : -2
                } else {
                    note.weeksUnhappy = 0
                    if note.share >= expected && p.morale < 80 { change = 1 }
                }
            }
            if note.promiseDeadline >= 0 {
                if note.minutes - note.minutesAtPromise >= ManagerCareer.promiseMinutes {
                    note.promiseDeadline = -1
                    change += 5
                    post(.player, title: "mc.inbox.promise.kept.title", body: "mc.inbox.promise.kept.body", [p.fullName])
                } else if today >= note.promiseDeadline {
                    note.promiseDeadline = -1
                    note.wantsToLeave = true
                    change -= 15
                    post(.player, title: "mc.inbox.promise.broken.title", body: "mc.inbox.promise.broken.body", [p.fullName],
                         action: InboxAction(.playerRequest, p.id))
                }
            } else if note.weeksUnhappy == 4 {
                post(.player, title: "mc.inbox.minutes.title", body: "mc.inbox.minutes.body", [p.fullName],
                     action: InboxAction(.playerRequest, p.id))
            } else if note.weeksUnhappy == 9 && !note.wantsToLeave {
                note.wantsToLeave = true
                post(.player, title: "mc.inbox.wantsout.title", body: "mc.inbox.wantsout.body", [p.fullName],
                     action: InboxAction(.playerRequest, p.id))
            }
            notes[p.id] = note
            if change != 0 { world.updatePlayer(p.id) { $0.morale = clamp($0.morale + change, 0, 100) } }
        }
    }

    /// Reminds the manager of the contracts that end with the season.
    mutating func warnAboutContracts() {
        for p in squad where p.contractEndYear <= season.year + 1 && p.loanedFromClubID < 0 {
            post(.player, title: "mc.inbox.contract.ending.title", body: "mc.inbox.contract.ending.body", [p.fullName],
                 action: InboxAction(.contract, p.id))
        }
    }
}
