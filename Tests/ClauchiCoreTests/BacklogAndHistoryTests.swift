import Foundation
import Testing
@testable import ClauchiCore

// 앱이 꺼져 있던 동안 쌓인 이벤트 — 통계에만 반영, 급식·성장은 없음
@Test func staleStopCountsButDoesNotFeed() {
    let engine = TestSupport.makeEngine(state: TestSupport.makeState(satiety: 50, level: 15))
    let eventTime = TestSupport.weekday9am
    let receivedAt = eventTime.addingTimeInterval(3 * 3600)
    let outputs = engine.handle(TestSupport.stopEvent(at: eventTime), receivedAt: receivedAt)
    #expect(outputs.isEmpty)
    #expect(engine.state.pet.satiety == 50)
    #expect(engine.state.pet.exp == 0)
    #expect(engine.state.lifetimeStops == 1)
    #expect(engine.state.dailyStops["2026-06-10"] == 1)
}

// 수천 건의 밀린 Stop이 와도 레벨이 오르거나 졸업하지 않는다
@Test func hugeBacklogDoesNotLevelOrGraduate() {
    let engine = TestSupport.makeEngine(state: TestSupport.makeState(satiety: 50, level: 29))
    let start = TestSupport.weekday9am
    let receivedAt = start.addingTimeInterval(90 * 86_400)
    for index in 0..<3000 {
        _ = engine.handle(TestSupport.stopEvent(at: start.addingTimeInterval(Double(index) * 120)),
                          receivedAt: receivedAt)
    }
    #expect(engine.state.pet.level == 29)
    #expect(engine.state.collection.isEmpty)
    #expect(engine.state.lifetimeStops == 3000)
}

@Test func freshStopStillFeeds() {
    let engine = TestSupport.makeEngine(state: TestSupport.makeState(satiety: 50, level: 15))
    let eventTime = TestSupport.weekday9am
    _ = engine.handle(TestSupport.stopEvent(at: eventTime),
                      receivedAt: eventTime.addingTimeInterval(2))
    #expect(engine.state.pet.satiety == 60)
    #expect(engine.state.pet.exp == 5)
    #expect(engine.state.dailyStops["2026-06-10"] == 1)
}

@Test func staleSessionStartKeepsStreakWithoutSpeaking() {
    let engine = TestSupport.makeEngine()
    let eventTime = TestSupport.weekday9am
    let event = ClaudeEvent(ts: eventTime, event: .sessionStart, sessionId: "s1")
    let outputs = engine.handle(event, receivedAt: eventTime.addingTimeInterval(86_400))
    #expect(outputs.isEmpty)
    #expect(engine.state.streakDays == 1)
}

@Test func sessionEndIsNotPetActivity() {
    let engine = TestSupport.makeEngine()
    let event = ClaudeEvent(ts: TestSupport.weekday9am, event: .sessionEnd, sessionId: "s1")
    #expect(engine.handle(event).isEmpty)
    #expect(engine.state.lastActivityAt == nil)
}

@Test func dailyHistoryKeyAndRecentDays() {
    let calendar = TestSupport.utcCalendar
    let today = TestSupport.weekday9am
    #expect(DailyHistory.key(for: today, calendar: calendar) == "2026-06-10")
    let days = DailyHistory.recentDays(["2026-06-10": 4, "2026-06-08": 2], days: 3,
                                       endingAt: today, calendar: calendar)
    #expect(days.map(\.count) == [2, 0, 4])   // 오래된 날 → 오늘
    #expect(days.last?.date == calendar.startOfDay(for: today))
}

@Test func dailyHistoryTrimsOldestDays() {
    let history = ["2026-06-08": 1, "2026-06-09": 2, "2026-06-10": 3]
    let trimmed = DailyHistory.trimmed(history, maxDays: 2)
    #expect(trimmed == ["2026-06-09": 2, "2026-06-10": 3])
    #expect(DailyHistory.trimmed(history, maxDays: 5) == history)
}

// 구버전 세이브 — 새 필드가 없어도 기본값으로 읽힌다
@Test func legacySaveDecodesWithNewFieldDefaults() throws {
    let legacy = """
    {"collection":[{"species":"rat","result":"graduated","daysLived":2,"finalLevel":30,"endedAt":"2026-06-01T00:00:00Z"}],
     "eventLogOffset":0,"pet":{"bornAt":"2026-06-10T00:00:00Z","criticalAccumulatedSeconds":0,"exp":0,"level":3,
     "mood":80,"satiety":100,"species":"ox","stage":"baby"},
     "settings":{"dialogueAIEnabled":true,"launchAtLogin":false,"restWeekdays":[1,7],"vacationMode":false},"version":1}
    """
    let state = try JSONDecoder.clauchi.decode(GameState.self, from: Data(legacy.utf8))
    #expect(state.pet.variant == .normal)
    #expect(state.collection.first?.resolvedVariant == .normal)
    #expect(state.dailyStops.isEmpty)
    #expect(state.missions == nil)
    #expect(state.lifetimeTalks == 0)
    #expect(state.settings.waitingSoundEnabled == false)
    // 저장 후 다시 읽어도 같다
    let roundTrip = try JSONDecoder.clauchi.decode(
        GameState.self, from: JSONEncoder.clauchi.encode(state))
    #expect(roundTrip == state)
}

@Test func eventDecodesSessionEndAndNotificationType() throws {
    let endLine = #"{"event":"session-end","sessionId":"a","ts":"2026-06-10T09:00:00Z"}"#
    #expect(ClaudeEvent.fromJSONLine(Data(endLine.utf8))?.event == .sessionEnd)
    let notification = ClaudeEvent(ts: TestSupport.weekday9am, event: .notification,
                                   sessionId: "a", notificationType: "permission_prompt")
    let decoded = ClaudeEvent.fromJSONLine(Data(try notification.jsonLine().utf8))
    #expect(decoded?.notificationType == "permission_prompt")
}

// 전부 읽은 큰 로그는 비우고, 아직 안 읽은 줄이 있으면 건드리지 않는다
@Test func logCompactsOnlyWhenFullyRead() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("clauchi-compact-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fileURL = directory.appendingPathComponent("events.jsonl")
    let line = try TestSupport.stopEvent(at: TestSupport.weekday9am).jsonLine() + "\n"
    try Data(String(repeating: line, count: 20).utf8).write(to: fileURL)

    let reader = EventLogReader(fileURL: fileURL)
    #expect(reader.compactIfFullyRead(thresholdBytes: 100) == false)   // 아직 안 읽음
    #expect(reader.readNewEvents().count == 20)
    #expect(reader.compactIfFullyRead(thresholdBytes: 1_000_000) == false)   // 임계값 미만
    #expect(reader.compactIfFullyRead(thresholdBytes: 100) == true)
    #expect(reader.offset == 0)
    #expect(try Data(contentsOf: fileURL).isEmpty)

    // 비운 뒤 새로 쓰인 줄은 정상적으로 읽힌다
    try Data(line.utf8).write(to: fileURL)
    #expect(reader.readNewEvents().count == 1)
}
