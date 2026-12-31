import Foundation

extension ManagerCareer {
    /// A manager career that carries on where a footballer's ended: the same world, the season under way
    /// and the dugout of his last club. Returns nil when that club is no longer in the world.
    static func start(from handover: ManagerHandover, seed: UInt64 = World.defaultSeed) -> ManagerCareer? {
        guard handover.world.club(handover.clubID) != nil else { return nil }
        var world = handover.world
        // The world is the footballer's; the seed only decides how the manager's own seasons unfold.
        world.seed = seed
        let name = "\(handover.firstName) \(handover.lastName)".trimmingCharacters(in: .whitespaces)
        var career = ManagerCareer(managerName: name, clubID: handover.clubID, seed: seed, world: world)
        // The initialiser opens a fresh season; the one the footballer left has its results and its calendar.
        career.season = handover.season
        let scout = career.makeScout()
        career.scouting.scouts = [scout]
        career.settleIntoClub()
        career.post(.board, title: "mc.inbox.welcome.title", body: "mc.inbox.welcome.body", [career.club.name, name])
        return career
    }
}
