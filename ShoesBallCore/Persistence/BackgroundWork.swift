import Foundation

/// Keeps the app alive long enough to finish a write when it is sent to the background in the middle of one.
enum BackgroundWork {
    static func run<T>(_ body: () throws -> T) rethrows -> T {
        #if os(iOS)
        let finished = DispatchSemaphore(value: 0)
        ProcessInfo.processInfo.performExpiringActivity(withReason: "Saving progress") { expired in
            // Called once when the time is granted and again if it runs out: only the first call waits.
            if !expired { finished.wait() }
        }
        defer { finished.signal() }
        #endif
        return try body()
    }
}
