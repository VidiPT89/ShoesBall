import Foundation
import Observation

/// The groups of the main menu.
enum MenuSection: String, CaseIterable, Identifiable, Hashable {
    case play, career, competitions, challenges, locker, settings

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .play: return "sportscourt.fill"
        case .career: return "briefcase.fill"
        case .competitions: return "trophy.fill"
        case .challenges: return "flame.fill"
        case .locker: return "shoe.2.fill"
        case .settings: return "gearshape.fill"
        }
    }

    /// The screens reached from this group, in the order they are offered.
    var routes: [Route] {
        switch self {
        case .play: return [.quickMatch]
        case .career: return [.managerSaves, .playerSaves]
        case .competitions: return [.competitions]
        case .challenges: return [.daily, .shootout, .training]
        case .locker: return [.boots, .editor, .records, .achievements]
        case .settings: return [.settings, .about]
        }
    }
}

enum Route: Hashable {
    case hub(MenuSection)
    case quickMatch
    case managerSaves, playerSaves
    case competitions
    case daily, shootout, training
    case boots, editor, records, achievements
    case settings, about

    /// Key stem of the title and of the one-line description.
    var key: String {
        switch self {
        case .hub(let section): return "menu." + section.rawValue
        case .quickMatch: return "menu.quickMatch"
        case .managerSaves: return "menu.manager"
        case .playerSaves: return "menu.player"
        case .competitions: return "menu.competitions"
        case .daily: return "menu.daily"
        case .shootout: return "menu.shootout"
        case .training: return "menu.training"
        case .boots: return "menu.boots"
        case .editor: return "menu.editor"
        case .records: return "menu.records"
        case .achievements: return "menu.achievements"
        case .settings: return "menu.settings"
        case .about: return "menu.about"
        }
    }

    var icon: String {
        switch self {
        case .hub(let section): return section.icon
        case .quickMatch: return "sportscourt.fill"
        case .managerSaves: return "person.badge.clock.fill"
        case .playerSaves: return "figure.soccer"
        case .competitions: return "trophy.fill"
        case .daily: return "calendar"
        case .shootout: return "scope"
        case .training: return "cone.fill"
        case .boots: return "shoe.2.fill"
        case .editor: return "paintbrush.fill"
        case .records: return "chart.bar.fill"
        case .achievements: return "medal.fill"
        case .settings: return "gearshape.fill"
        case .about: return "info.circle.fill"
        }
    }
}

/// A plain stack of screens on top of the main menu.
@Observable
final class Router {
    var path: [Route] = []
    /// The group highlighted in the sidebar on wide layouts.
    var section: MenuSection = .play

    var current: Route? { path.last }

    func push(_ route: Route) { path.append(route) }

    func pop() {
        if !path.isEmpty { path.removeLast() }
    }

    func home() { path.removeAll() }

    func open(_ route: Route) {
        path = [route]
    }
}
