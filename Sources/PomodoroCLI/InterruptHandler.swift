import Foundation

/// Watches for Ctrl+C. The first one is reported through ``isInterrupted``; a second one exits at once.
final class InterruptHandler: @unchecked Sendable {
    private var count = 0
    private let lock = NSLock()
    private var source: DispatchSourceSignal?

    func start() {
        signal(SIGINT, SIG_IGN)
        // A global queue, so a second Ctrl+C still works while the main thread waits in readLine().
        let source = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
        source.setEventHandler { [weak self] in self?.handle() }
        source.resume()
        self.source = source
    }

    var isInterrupted: Bool {
        lock.lock()
        defer { lock.unlock() }
        return count > 0
    }

    func stop() {
        source?.cancel()
        source = nil
        signal(SIGINT, SIG_DFL)
    }

    private func handle() {
        lock.lock()
        count += 1
        let current = count
        lock.unlock()
        if current > 1 { exit(0) }
    }
}
