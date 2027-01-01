import HookReplies
import EventBridge
import Foundation
import Observation
import SessionState

@MainActor
@Observable
final class LocalActionController: AppFeatureService {
    let store: ActionStore
    private(set) var status = "Local response receiver stopped."
    @ObservationIgnored private let sessions: SessionStore
    @ObservationIgnored private let transport: ActionTransport
    @ObservationIgnored private var providers: Set<Agent> = []
    @ObservationIgnored private var generation: UUID?
    @ObservationIgnored private var observation: ObservationLoop<[SessionSnapshot]>?
    @ObservationIgnored private var reminders = QuestionReminder()
    @ObservationIgnored var remind: ((SessionKey, UUID) -> Void)?

    @ObservationIgnored private var timer: DispatchSourceTimer?
    @ObservationIgnored private var runtimeActive = false
    /// Agents the user chose to answer in Bunlet. Offers from any other agent are closed at once, so its own
    /// terminal prompt appears without waiting.
    @ObservationIgnored private var consented: Set<Agent>

    @ObservationIgnored private var questionAgents: Set<Agent>

    private let wallMs: () -> Int64

    init(store: ActionStore, sessions: SessionStore, endpoint: BridgeEndpoint = .standard, consented: Set<Agent> = [],
         questionAgents: Set<Agent> = [], wallMs: @escaping () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }) {
        self.wallMs = wallMs
        self.store = store
        self.sessions = sessions
        transport = ActionTransport(endpoint: endpoint)
        self.consented = consented
        self.questionAgents = questionAgents
    }

    /// Monitored agents that also have consent.
    private var answering: Set<Agent> { providers.intersection(consented) }

    func start() {
        runtimeActive = true
        updateAvailability()
    }

    private func startReceiver() {
        guard generation == nil else { return }
        let current = UUID()
        generation = current
        let inbox = ActionInbox { [weak self] batch, overflow in
            guard let self, self.generation == current else { return }
            if overflow {
                self.stopReceiver()
                self.status = "Local response intake overflowed. Pause and resume Agents before responding."
                return
            }
            for event in batch {
                switch event {
                case .offer(let link, let offer):
                    if !self.accepts(offer) || !self.store.receive(offer, link: link, nowMs: self.wallMs(), nowNs: self.nowNs()) {
                        self.transport.close(link: link)
                    }
                case .receipt(let link, let receipt):
                    if let answered = self.store.acknowledge(link: link, receipt: receipt) { self.noteAnswer(answered) }
                case .closed(let link, let dispatched): self.store.closed(link: link, dispatched: dispatched)
                case .capacity: self.status = "Local response connection capacity reached. Return to the terminal for that request."
                }
            }
            self.refreshEvidence()
        }
        do {
            try transport.start(onOffer: { inbox.receive(.offer($0, $1)) },
                                onReceipt: { inbox.receive(.receipt($0, $1)) },
                                onClose: { inbox.receive(.closed($0, $1)) },
                                onCapacity: { inbox.receive(.capacity) })
            store.setReceiverAvailable(true)
            status = "Listening for local responses."
            observation = ObservationLoop({ [sessions] in sessions.sessions }) { [weak self] _ in self?.refreshEvidence() }
            refreshEvidence()
        } catch {
            generation = nil
            store.setReceiverAvailable(false)
            status = "Local response receiver unavailable. Pause and resume Agents to retry."
        }
    }

    /// OpenCode is left out: its receipt only confirms the plugin, and it reports when a permission is resolved.
    private func noteAnswer(_ action: ActionSnapshot) {
        guard action.offer.kind == .permission, action.offer.provider != .opencode,
              let request = action.observedRequestID else { return }
        sessions.markAnswered(SessionKey(agent: action.offer.provider, sessionID: action.offer.sessionID),
                              requestID: request, allowed: action.choice != .deny)
    }

    func stop() {
        runtimeActive = false
        stopReceiver()
    }

    private func stopReceiver() {
        generation = nil
        observation?.cancel()
        observation = nil
        timer?.cancel()
        timer = nil
        transport.stop()
        store.stop()
        status = "Local response receiver stopped. Retained requests are not resolved."
        scheduleExpiry()
    }

    func setEnabledProviders(_ providers: Set<Agent>) {
        self.providers = providers
        updateAvailability()
        refreshEvidence()
    }

    @ObservationIgnored private var islandAvailable = false

    func setIslandAvailable(_ available: Bool) {
        islandAvailable = available
        updateAvailability()
    }

    private var answeringQuestions: Set<Agent> {
        guard islandAvailable else { return [] }
        return providers.intersection(questionAgents).filter { $0.usesQuestionTool || consented.contains($0) }
    }

    private func updateQuestionAccess() {
        let allowed = answeringQuestions
        transport.setEnabledProviders(answering, questions: allowed)
        for request in store.snapshots where !accepts(request.offer) &&
            (request.phase == .available || request.phase == .awaitingEvidence || request.phase == .sending) {
            cancel(request.id)
        }
    }

    func accepts(_ offer: ActionOffer) -> Bool {
        switch offer.kind {
        case .permission: offer.provider.supportsApprovals && answering.contains(offer.provider)
        case .question: answeringQuestions.contains(offer.provider)
        case .followUp: false
        }
    }

    var toolQuestions: [ActionSnapshot] {
        store.snapshots.filter { $0.offer.isToolQuestion && $0.phase == .available }
    }

    func setConsent(_ agents: Set<Agent>, questionAgents: Set<Agent> = []) {
        consented = agents
        self.questionAgents = questionAgents
        updateAvailability()
        refreshEvidence()
    }

    private func updateAvailability() {
        updateQuestionAccess()
        if runtimeActive && (!answering.isEmpty || !answeringQuestions.isEmpty) {
            startReceiver()
        } else {
            stopReceiver()
            status = consented.isEmpty && questionAgents.isEmpty ? "Local responses disabled. Connect actions to opt in." : "Local responses paused with agent monitoring."
        }
    }

    func refreshEvidence() {
        let allowed = generation == nil ? Set<Agent>() : answering.union(answeringQuestions)
        let close = store.reconcile(sessions: sessions.sessions, providers: allowed, nowNs: nowNs())
        for link in close { transport.close(link: link) }
        scheduleExpiry()
    }

    func send(_ id: UUID, choice: ActionChoice) {
        guard generation != nil, store.receiverAvailable else { return }
        refreshEvidence()
        guard let (link, decision) = store.prepare(id, choice: choice) else { return }
        transport.respond(link: link, decision: decision)
        scheduleExpiry()
    }

    func cancel(_ id: UUID) {
        if let link = store.cancel(id) { transport.close(link: link) }
        scheduleExpiry()
    }

    private func scheduleExpiry() {
        timer?.cancel()
        timer = nil
        let current = generation
        let now = nowNs()
        let reminder = reminders.update(store.snapshots, now: now) { key, id in
            self.remind?(key, id)
        }
        guard let next = [store.nextDeadlineNs, reminder].compactMap({ $0 }).min() else { return }
        let delay = next > now ? next - now : 0
        let source = DispatchSource.makeTimerSource(queue: .main)
        source.schedule(deadline: .now() + .nanoseconds(Int(delay)), leeway: .milliseconds(5))
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.generation == current else { return }
                self.refreshEvidence()
            }
        }
        timer = source
        source.resume()
    }

    private func nowNs() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
}
