import Foundation

/// Writes a career to its slot off the main thread, one save at a time.
/// When states arrive faster than the disk takes them, only the latest waits: the ones in between are skipped.
final class CareerSaveWriter<Payload: Codable>: @unchecked Sendable {
    private struct Job {
        var payload: Payload
        var summary: [String: String]
    }

    private let store: SaveStore
    private let kind: String
    private let slot: Int
    private let queue = DispatchQueue(label: "dev.ividi.ShoesBall.saves", qos: .utility)
    private let lock = NSLock()
    private var pending: Job?
    private var writing = false
    /// Called on the main thread after every attempt: the header that was written, or nil when writing failed.
    var onFinish: ((SaveHeader?) -> Void)?

    init(store: SaveStore, kind: String, slot: Int) {
        self.store = store
        self.kind = kind
        self.slot = slot
    }

    func submit(_ payload: Payload, summary: [String: String]) {
        lock.lock()
        pending = Job(payload: payload, summary: summary)
        let start = !writing
        if start { writing = true }
        lock.unlock()
        if start { queue.async { self.drain() } }
    }

    private func drain() {
        while true {
            lock.lock()
            guard let job = pending else {
                writing = false
                lock.unlock()
                return
            }
            pending = nil
            lock.unlock()

            let date = Date()
            var header: SaveHeader?
            do {
                try store.save(job.payload, kind: kind, slot: slot, summary: job.summary, savedAt: date)
                header = SaveHeader(version: store.currentVersion, kind: kind, savedAt: date, summary: job.summary)
            } catch {
                // The store never removes the previous save before the new one is safely on disk, so nothing is lost here.
                header = nil
            }
            let written = header
            DispatchQueue.main.async { self.onFinish?(written) }
        }
    }
}
