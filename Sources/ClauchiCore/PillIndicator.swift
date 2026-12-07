import Foundation

// 알약 오른쪽 상태 표시 — 무엇을 가장 먼저 알려야 하는지 우선순위로 하나만 고른다 (순수 계산)
// 우선순위: 허락 대기 > 위독 > 배고픔 > 작업 중 > 작업 완료 > 평소
public enum PillIndicator: Equatable, Sendable {
    case waiting(count: Int, projectName: String)
    case critical
    case hungry
    case working(count: Int)
    case done
    case idle

    public static func resolve(visualState: VisualState, sessions: [SessionInfo]) -> PillIndicator {
        let waiting = sessions.filter { $0.status == .waiting }
        if let first = waiting.first {
            return .waiting(count: waiting.count, projectName: first.projectName)
        }
        if visualState == .critical { return .critical }
        if visualState == .hungry { return .hungry }
        let workingCount = sessions.filter { $0.status == .working }.count
        if workingCount > 0 { return .working(count: workingCount) }
        if sessions.contains(where: { $0.status == .done }) { return .done }
        return .idle
    }

    // 툴팁·접근성 설명
    public var summary: String {
        switch self {
        case .waiting(let count, let projectName):
            count > 1 ? "Claude가 \(count)곳에서 허락을 기다려요 (\(projectName) 외)"
                      : "Claude가 \(projectName)에서 허락을 기다려요"
        case .critical: "펫이 위독해요 — Claude 작업이나 밥 주기가 필요해요"
        case .hungry: "펫이 배고파요"
        case .working(let count): count > 1 ? "Claude 세션 \(count)개가 작업 중" : "Claude가 작업 중"
        case .done: "Claude 작업이 끝났어요"
        case .idle: "평온한 상태"
        }
    }
}
