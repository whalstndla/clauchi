import Foundation

// Claude Code 세션별 현재 상태 — 알약의 상태 표시기용 (순수 상태 머신, 저장하지 않는다)
public enum SessionStatus: String, Equatable, Sendable {
    case working    // Claude가 작업 중 (프롬프트 접수·도구 사용)
    case waiting    // Claude가 주인의 허락·입력을 기다리는 중
    case done       // 턴이 끝나 결과가 준비됨
    case idle       // 세션은 열려 있지만 아직 한 일이 없음
}

public struct SessionInfo: Equatable, Sendable, Identifiable {
    public let id: String
    public var workingDirectory: String?
    public var status: SessionStatus
    public var lastEventAt: Date

    // 화면 표시용 프로젝트 이름 — 작업 폴더의 마지막 경로 조각
    public var projectName: String {
        guard let workingDirectory, !workingDirectory.isEmpty else { return "세션" }
        return workingDirectory.split(separator: "/").last.map(String.init) ?? "세션"
    }
}

public struct SessionTracker: Sendable {
    // 이 시간 동안 소식이 없으면 목록에서 뺀다 (종료 훅을 못 받은 세션 정리)
    public var workingExpirySeconds: TimeInterval = 15 * 60
    public var quietExpirySeconds: TimeInterval = 30 * 60
    public var waitingExpirySeconds: TimeInterval = 4 * 3600

    private var sessions: [String: SessionInfo] = [:]

    public init() {}

    public mutating func handle(_ event: ClaudeEvent) {
        if event.event == .sessionEnd {
            sessions.removeValue(forKey: event.sessionId)
            return
        }
        var info = sessions[event.sessionId]
            ?? SessionInfo(id: event.sessionId, workingDirectory: event.cwd,
                           status: .idle, lastEventAt: event.ts)
        // 늦게 도착한 옛 이벤트가 최신 상태를 덮어쓰지 않게 한다
        guard event.ts >= info.lastEventAt else { return }
        if let cwd = event.cwd { info.workingDirectory = cwd }
        info.lastEventAt = event.ts
        info.status = Self.status(after: event, current: info.status)
        sessions[event.sessionId] = info
    }

    private static func status(after event: ClaudeEvent, current: SessionStatus) -> SessionStatus {
        switch event.event {
        case .sessionStart: .idle
        case .userPrompt, .toolUse: .working
        case .stop: .done
        case .notification: .waiting
        case .sessionEnd: current
        }
    }

    // 지금 살아 있는 세션 — 대기 → 작업 → 완료 → 유휴 순, 같은 상태면 최근 순
    public func active(now: Date) -> [SessionInfo] {
        sessions.values
            .filter { now.timeIntervalSince($0.lastEventAt) < expiry(for: $0.status) }
            .sorted { lhs, rhs in
                let leftRank = Self.rank(lhs.status), rightRank = Self.rank(rhs.status)
                if leftRank != rightRank { return leftRank < rightRank }
                if lhs.lastEventAt != rhs.lastEventAt { return lhs.lastEventAt > rhs.lastEventAt }
                return lhs.id < rhs.id
            }
    }

    // 만료된 세션을 메모리에서 정리
    public mutating func prune(now: Date) {
        sessions = sessions.filter { now.timeIntervalSince($0.value.lastEventAt) < expiry(for: $0.value.status) }
    }

    public func count(of status: SessionStatus, now: Date) -> Int {
        active(now: now).filter { $0.status == status }.count
    }

    private func expiry(for status: SessionStatus) -> TimeInterval {
        switch status {
        case .working: workingExpirySeconds
        case .waiting: waitingExpirySeconds
        case .done, .idle: quietExpirySeconds
        }
    }

    private static func rank(_ status: SessionStatus) -> Int {
        switch status {
        case .waiting: 0
        case .working: 1
        case .done: 2
        case .idle: 3
        }
    }
}
