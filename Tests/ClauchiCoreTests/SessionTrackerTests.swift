import Foundation
import Testing
@testable import ClauchiCore

private func event(_ kind: ClaudeEventKind, _ session: String, at offset: TimeInterval,
                   cwd: String? = nil) -> ClaudeEvent {
    ClaudeEvent(ts: TestSupport.weekday9am.addingTimeInterval(offset), event: kind,
                sessionId: session, cwd: cwd)
}

@Test func sessionStatusFollowsEvents() {
    var tracker = SessionTracker()
    let now = TestSupport.weekday9am.addingTimeInterval(100)
    tracker.handle(event(.sessionStart, "a", at: 0, cwd: "/Users/me/work/shop-api"))
    #expect(tracker.active(now: now).first?.status == .idle)
    tracker.handle(event(.userPrompt, "a", at: 10))
    #expect(tracker.active(now: now).first?.status == .working)
    tracker.handle(event(.notification, "a", at: 20))
    #expect(tracker.active(now: now).first?.status == .waiting)
    tracker.handle(event(.toolUse, "a", at: 30))     // 허락해 주면 다시 작업 중
    #expect(tracker.active(now: now).first?.status == .working)
    tracker.handle(event(.stop, "a", at: 40))
    #expect(tracker.active(now: now).first?.status == .done)
    #expect(tracker.active(now: now).first?.projectName == "shop-api")
}

@Test func sessionEndRemovesSession() {
    var tracker = SessionTracker()
    tracker.handle(event(.userPrompt, "a", at: 0))
    tracker.handle(event(.sessionEnd, "a", at: 5))
    #expect(tracker.active(now: TestSupport.weekday9am.addingTimeInterval(10)).isEmpty)
}

@Test func waitingSessionsComeFirst() {
    var tracker = SessionTracker()
    tracker.handle(event(.stop, "done", at: 0))
    tracker.handle(event(.toolUse, "working", at: 1))
    tracker.handle(event(.notification, "waiting", at: 2))
    let now = TestSupport.weekday9am.addingTimeInterval(10)
    #expect(tracker.active(now: now).map(\.id) == ["waiting", "working", "done"])
    #expect(tracker.count(of: .waiting, now: now) == 1)
}

// 종료 훅 없이 사라진 세션은 시간이 지나면 목록에서 빠진다. 대기는 더 오래 남긴다
@Test func silentSessionsExpire() {
    var tracker = SessionTracker()
    tracker.handle(event(.toolUse, "working", at: 0))
    tracker.handle(event(.notification, "waiting", at: 0))
    let later = TestSupport.weekday9am.addingTimeInterval(20 * 60)
    #expect(tracker.active(now: later).map(\.id) == ["waiting"])
    tracker.prune(now: later)
    #expect(tracker.active(now: TestSupport.weekday9am).map(\.id) == ["waiting"])
}

@Test func olderEventDoesNotOverwriteNewerStatus() {
    var tracker = SessionTracker()
    tracker.handle(event(.stop, "a", at: 50))
    tracker.handle(event(.toolUse, "a", at: 10))   // 늦게 도착한 옛 이벤트
    #expect(tracker.active(now: TestSupport.weekday9am.addingTimeInterval(60)).first?.status == .done)
}

@Test func projectNameFallsBackWhenDirectoryUnknown() {
    let info = SessionInfo(id: "a", workingDirectory: nil, status: .idle,
                           lastEventAt: TestSupport.weekday9am)
    #expect(info.projectName == "세션")
}

// MARK: - 알약 표시 우선순위

private func session(_ status: SessionStatus, id: String = "a") -> SessionInfo {
    SessionInfo(id: id, workingDirectory: "/tmp/proj", status: status,
                lastEventAt: TestSupport.weekday9am)
}

@Test func waitingBeatsEverythingOnPill() {
    let indicator = PillIndicator.resolve(
        visualState: .critical,
        sessions: [session(.working), session(.waiting, id: "b")])
    #expect(indicator == .waiting(count: 1, projectName: "proj"))
}

@Test func pillPriorityOrder() {
    #expect(PillIndicator.resolve(visualState: .critical, sessions: [session(.working)]) == .critical)
    #expect(PillIndicator.resolve(visualState: .hungry, sessions: [session(.working)]) == .hungry)
    #expect(PillIndicator.resolve(visualState: .idle,
                                  sessions: [session(.working), session(.working, id: "b")])
            == .working(count: 2))
    #expect(PillIndicator.resolve(visualState: .idle, sessions: [session(.done)]) == .done)
    #expect(PillIndicator.resolve(visualState: .sleeping, sessions: []) == .idle)
    #expect(!PillIndicator.idle.summary.isEmpty)
}

// MARK: - 토스트 시간 · 체크섬

@Test func toastStaysLongerForLongerText() {
    #expect(ToastTiming.displaySeconds(for: "짧아") == ToastTiming.minimumSeconds)
    let long = String(repeating: "가", count: 40)
    #expect(ToastTiming.displaySeconds(for: long) > ToastTiming.minimumSeconds)
    #expect(ToastTiming.displaySeconds(for: String(repeating: "가", count: 500))
            == ToastTiming.maximumSeconds)
}

@Test func checksumMatchesShasumOutputFormat() {
    let data = Data("clauchi".utf8)
    let hex = ChecksumVerifier.sha256Hex(of: data)
    #expect(hex.count == 64)
    #expect(ChecksumVerifier.matches(data: data, checksumFileText: "\(hex)  Clauchi-v1.zip\n"))
    #expect(ChecksumVerifier.matches(data: data, checksumFileText: hex.uppercased()))
    #expect(!ChecksumVerifier.matches(data: Data("tampered".utf8), checksumFileText: hex))
    #expect(!ChecksumVerifier.matches(data: data, checksumFileText: "not-a-hash"))
    #expect(ChecksumVerifier.parseChecksumFile("") == nil)
}
