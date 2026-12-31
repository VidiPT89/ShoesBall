import Foundation
import Observation

enum Route: Hashable {
    case quickMatch
    case settings
    case about
}

/// A plain stack of screens on top of the main menu.
@Observable
final class Router {
    var path: [Route] = []

    var current: Route? { path.last }

    func push(_ route: Route) { path.append(route) }

    func pop() {
        if !path.isEmpty { path.removeLast() }
    }

    func home() { path.removeAll() }
}
