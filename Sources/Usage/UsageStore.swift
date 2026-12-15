import EventBridge
import Foundation
import Observation

public enum UsageFailure: Error, Sendable {
    case awaitingSource, accountChanged, signedOut, unsupportedAccount, sourceUnavailable, malformed, timedOut
    /// The agent's command-line program is missing, or too old to report limits.
    case notInstalled, outdated

    /// Only the user can fix these, so retrying soon does not help.
    public var needsUser: Bool { self == .signedOut || self == .notInstalled || self == .outdated }
}

public struct UsageWindow: Equatable, Sendable {
    public let id: String
    public let usedPercent: Double
    public let durationMinutes: Int?
    public let resetsAtMs: Int64?
}

/// Source identity distinguishes anonymous observations; it never asserts account identity.
public struct UsageObservation: Equatable, Sendable {
    public let provider: String
    public let sourceID: String
    public let accountID: String?
    public let receivedAtMs: Int64
    public let measuredAtMs: Int64?
    public let windows: [UsageWindow]
    public let failure: UsageFailure?

    public static func failed(_ agent: Agent, sourceID: String, _ failure: UsageFailure) -> UsageObservation {
        UsageObservation(provider: agent.rawValue, sourceID: sourceID, accountID: nil,
                         receivedAtMs: Int64(Date().timeIntervalSince1970 * 1000),
                         measuredAtMs: nil, windows: [], failure: failure)
    }
}

/// A source's kept quota reading as the badge shows it (decision 0036).
/// `failure` describes a failed reading or a failed refresh of a good reading.
public struct UsageSnapshot: Equatable, Sendable {
    public let observation: UsageObservation
    public var failure: UsageFailure? = nil

    public init(observation: UsageObservation, failure: UsageFailure? = nil) {
        self.observation = observation
        self.failure = failure
    }
}

@MainActor
@Observable
public final class UsageStore {
    public private(set) var observations: [UsageObservation] = []
    /// A failed or empty refresh after a kept reading, by source. A later reading with windows clears it.
    private var failures: [String: UsageFailure] = [:]
    /// Agents whose limits are being read now.
    public private(set) var reading: Set<Agent> = []

    public func setReading(_ isReading: Bool, for agent: Agent) {
        if isReading { reading.insert(agent) } else { reading.remove(agent) }
    }

    public init() { }

    @discardableResult
    public func apply(_ observation: UsageObservation) -> Bool {
        guard UsageValidation.accepts(observation) else { return false }
        let key = Self.key(observation)
        if let index = observations.firstIndex(where: { Self.key($0) == key }) {
            let previous = observations[index]
            guard observation.receivedAtMs >= previous.receivedAtMs else { return false }
            if observation.windows.isEmpty, !previous.windows.isEmpty, !Self.endsReading(observation, previous: previous) {
                // Decision 0036: a failed or empty read never hides the last good reading.
                failures[key] = observation.failure ?? .awaitingSource
            } else {
                observations[index] = observation
                failures[key] = nil
            }
        } else {
            guard observations.count < 128 else { return false }
            observations.append(observation)
        }
        return true
    }

    /// Ends the previous reading on sign-out, account change, unsupported account, or a permanent one-shot CLI failure.
    private static func endsReading(_ observation: UsageObservation, previous: UsageObservation) -> Bool {
        if observation.failure == .accountChanged || observation.failure == .signedOut || observation.failure == .unsupportedAccount {
            return true
        }
        if let old = previous.accountID, let new = observation.accountID, old != new { return true }
        return (observation.provider == Agent.claude.rawValue || observation.provider == Agent.antigravity.rawValue)
            && observation.failure != .timedOut && observation.failure != .sourceUnavailable
    }

    public func snapshots(activeProviders: Set<Agent>) -> [UsageSnapshot] {
        observations.filter { observation in
            Agent(rawValue: observation.provider).map(activeProviders.contains) ?? false
        }.sorted {
            $0.provider == $1.provider ? $0.sourceID < $1.sourceID : $0.provider < $1.provider
        }.map { UsageSnapshot(observation: $0, failure: failures[Self.key($0)] ?? $0.failure) }
    }

    /// Agents with any kept reading. Their badges stay after their sessions leave the list (decision 0036).
    /// An agent that is not installed gets no badge of its own.
    public var providersWithReadings: Set<Agent> {
        Set(observations.filter { $0.failure != .notInstalled }.compactMap { Agent(rawValue: $0.provider) })
    }

    private static func key(_ observation: UsageObservation) -> String {
        "\(observation.provider)\u{1F}\(observation.sourceID)"
    }
}
