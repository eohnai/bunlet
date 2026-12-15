import Foundation
import SessionState

/// Wakes once when the soonest quiet session ages past `sessionCleanupMinutes` and refreshes `visibleSessions`.
/// Schedules nothing when no listed session can expire.
@MainActor
final class QuietSessionScheduler {
    private let sessions: SessionStore
    private let settings: BunletSettings
    private let nowMs: () -> Int64
    private let sleep: (Duration) async throws -> Void
    private var observation: ObservationLoop<Int64?>?
    private var timerTask: Task<Void, Never>?

    init(
        sessions: SessionStore,
        settings: BunletSettings,
        nowMs: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1_000) },
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.sessions = sessions
        self.settings = settings
        self.nowMs = nowMs
        self.sleep = sleep
    }

    func start() {
        guard observation == nil else { return }
        observation = ObservationLoop({ [sessions, settings, nowMs] in
            let now = nowMs()
            let listed = settings.visibleSessions(sessions.sessions, nowMs: now)
            return NotchPresentation.nextCleanupDelayMs(listed, limitMinutes: settings.sessionCleanupMinutes, nowMs: now)
        }) { [weak self] delayMs in
            self?.schedule(afterMs: delayMs)
        }
    }

    func stop() {
        observation?.cancel()
        observation = nil
        timerTask?.cancel()
        timerTask = nil
    }

    private func schedule(afterMs delayMs: Int64?) {
        timerTask?.cancel()
        timerTask = nil
        guard let delayMs else { return }
        timerTask = Task { [weak self, sleep] in
            do { try await sleep(.milliseconds(delayMs)) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            self.timerTask = nil
            self.settings.refreshVisibleSessions()
        }
    }
}
