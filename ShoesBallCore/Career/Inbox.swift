import Foundation

enum InboxCategory: String, Codable, CaseIterable {
    case news, board, player, transfer, scouting, press, medical, academy
}

/// What a message lets the manager act on, and the id of that thing.
struct InboxAction: Codable, Hashable {
    enum Kind: String, Codable {
        case transferOffer, playerRequest, negotiation, scoutReport, pressConference, jobOffer, contract, youth
    }

    var kind: Kind
    var targetID: Int

    init(_ kind: Kind, _ targetID: Int) {
        self.kind = kind
        self.targetID = targetID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.value(.kind, .playerRequest)
        targetID = try c.value(.targetID, -1)
    }
}

struct InboxMessage: Codable, Hashable, Identifiable {
    var id: Int
    /// Day of the season on which it arrived.
    var day: Int
    var seasonYear: Int
    var category: InboxCategory
    var titleKey: String
    var bodyKey: String
    /// Shared by the title and the body, in the order of their placeholders.
    var arguments: [String]
    var isRead: Bool
    var action: InboxAction?

    init(id: Int, day: Int, seasonYear: Int, category: InboxCategory, titleKey: String, bodyKey: String,
         arguments: [String] = [], action: InboxAction? = nil) {
        self.id = id
        self.day = day
        self.seasonYear = seasonYear
        self.category = category
        self.titleKey = titleKey
        self.bodyKey = bodyKey
        self.arguments = arguments
        self.action = action
        isRead = false
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        day = try c.value(.day, 0)
        seasonYear = try c.value(.seasonYear, World.firstSeasonYear)
        category = try c.value(.category, .news)
        titleKey = try c.value(.titleKey, "")
        bodyKey = try c.value(.bodyKey, "")
        arguments = try c.value(.arguments, [])
        isRead = try c.value(.isRead, false)
        action = try c.decodeIfPresent(InboxAction.self, forKey: .action)
    }
}

extension ManagerCareer {
    static let inboxLimit = 400

    var unreadCount: Int { inbox.filter { !$0.isRead }.count }

    func messages(in category: InboxCategory) -> [InboxMessage] {
        inbox.filter { $0.category == category }
    }

    /// Adds a message at the top of the inbox and returns its id.
    @discardableResult
    mutating func post(_ category: InboxCategory, title: String, body: String, _ arguments: [String] = [],
                       action: InboxAction? = nil) -> Int {
        let message = InboxMessage(id: nextMessageID, day: season.day, seasonYear: season.year, category: category,
                                   titleKey: title, bodyKey: body, arguments: arguments, action: action)
        nextMessageID += 1
        inbox.insert(message, at: 0)
        if inbox.count > ManagerCareer.inboxLimit {
            // The oldest messages go first; the save must not grow for ever.
            inbox.removeLast(inbox.count - ManagerCareer.inboxLimit)
        }
        return message.id
    }

    mutating func markRead(messageID: Int) {
        guard let i = inbox.firstIndex(where: { $0.id == messageID }) else { return }
        inbox[i].isRead = true
    }

    mutating func markAllRead() {
        for i in inbox.indices { inbox[i].isRead = true }
    }

    mutating func deleteMessage(id: Int) {
        inbox.removeAll { $0.id == id }
    }
}
