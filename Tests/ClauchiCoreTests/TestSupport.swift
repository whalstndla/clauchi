import Foundation
@testable import ClauchiCore

// 테스트 공용 헬퍼 — UTC 고정 달력, 결정적 랜덤
enum TestSupport {
    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    // 2026-06-10(수) 09:00 UTC — 평일 기준 시각
    static let weekday9am = Date(timeIntervalSince1970: 1_781_082_000)

    static func makeState(satiety: Double = 100, stage: Stage = .adult,
                          level: Int = 15, exp: Int = 0,
                          species: Species = .tiger,
                          settings: GameSettings = GameSettings(
                              restWeekdays: [], vacationMode: false,
                              dialogueAIEnabled: true, launchAtLogin: false),
                          collection: [CollectionRecord] = [],
                          mood: Double = 50,   // 중립 — 행복 보너스 미발동 기준
                          now: Date = weekday9am) -> GameState {
        GameState(version: 1,
                  pet: PetState(species: species, stage: stage, level: level, exp: exp,
                                satiety: satiety, mood: mood, bornAt: now,
                                criticalAccumulatedSeconds: 0),
                  collection: collection, settings: settings, eventLogOffset: 0,
                  lastChatterAt: nil, lastActivityAt: nil, continuousWorkStartedAt: nil)
    }

    // 기본 테스트 설정 — 오늘의 미션·황금 변종을 꺼서, 급식·성장 수치를 검증하는 기존
    // 테스트가 미션 보상 EXP나 추가 랜덤 소비에 영향받지 않게 한다. 미션 테스트는 config를 넘긴다.
    static var quietConfig: GameConfig {
        var config = GameConfig()
        config.missionsPerDay = 0
        config.goldenVariantChance = 0
        return config
    }

    static func makeEngine(state: GameState? = nil,
                           hatchPool: [Species] = [.rat, .ox, .tiger, .rabbit],
                           config: GameConfig = quietConfig,
                           random: @escaping () -> Double = { 0 }) -> PetEngine {
        PetEngine(config: config, state: state ?? makeState(), hatchPool: hatchPool,
                  calendar: utcCalendar, random: random)
    }

    static func stopEvent(at date: Date, session: String = "s1") -> ClaudeEvent {
        ClaudeEvent(ts: date, event: .stop, sessionId: session, cwd: nil)
    }
}
