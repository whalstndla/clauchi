import Foundation

// 게임 튜닝 수치 — 하드코딩 금지, 전부 여기로 모은다 (스펙 §5)
public struct GameConfig: Codable, Equatable, Sendable {
    public var satietyPerStop: Double = 10            // Stop 1회 포만감
    public var satietyPerManualFeed: Double = 20      // 수동 밥주기 1회 포만감
    public var manualFeedCooldownSeconds: TimeInterval = 300  // 수동 밥주기 5분 쿨다운
    public var satietyGainCapPerMinute: Double = 20   // 분당 포만감 획득 상한
    public var expPerStop: Int = 5                    // Stop 1회 EXP
    public var satietyPerToolUse: Double = 2          // tool-use(능동 작업) 1회 포만감 — Stop의 1/5
    public var expPerToolUse: Int = 1                 // tool-use 1회 EXP
    public var toolUseExpGainCapPerMinute: Int = 6    // 분당 tool-use EXP 상한 (폭주 방지)
    public var satietyDecayPerHour: Double = 10       // 깨어있는 1시간당 감소
    public var hatchExp: Int = 30                     // 알 → 아기
    public var adultLevel: Int = 5                    // 아기 → 성체
    public var rerollLockLevel: Int = 10              // 이 레벨 이상이면 리세마라 잠금
    public var graduateLevel: Int = 30                // 성체 → 졸업
    public var hungryThreshold: Double = 20           // 배고픔 경고선
    public var criticalSecondsToDeath: TimeInterval = 6 * 3600
    public var tickDeltaCapSeconds: TimeInterval = 5  // 틱 간격 상한 (잠자기 공백 무시)
    public var workingWindowSeconds: TimeInterval = 30
    public var sleepAfterIdleSeconds: TimeInterval = 600
    public var chatterCooldownSeconds: TimeInterval = 1800
    public var longWorkSeconds: TimeInterval = 3600
    public var returnGreetingAfterSeconds: TimeInterval = 8 * 3600
    public var greetingGapSeconds: TimeInterval = 1800
    public var notificationSpeakCooldownSeconds: TimeInterval = 300
    public var promptReactionCooldownSeconds: TimeInterval = 90   // 프롬프트 반응 쿨다운
    public var promptReactionFreshnessSeconds: TimeInterval = 120   // 이보다 오래된 프롬프트 반응은 버림 (백로그 리플레이 폭주 방지)

    // 기분 (스펙 §5 — 사용자 요청으로 관리 스탯으로 승격)
    public var moodPerPet: Double = 10                // 쓰다듬기 1회
    public var moodGainCapPerMinute: Double = 20      // 쓰다듬기 분당 상한
    public var moodPerStop: Double = 2                // 밥 먹을 때
    public var moodPerLevelUp: Double = 15
    public var moodPerStageChange: Double = 30        // 부화/진화
    public var moodDecayPerHour: Double = 5
    public var moodExtraDecayWhenHungryPerHour: Double = 10
    public var moodRestGainPerHour: Double = 5        // 휴일에 놀면서 회복
    public var moodHappyThreshold: Double = 70        // 이상이면 EXP 보너스
    public var moodSadThreshold: Double = 25          // 이하면 시무룩 표정
    public var happyExpBonusPerStop: Int = 1

    // 연속 사용일(스트릭) 마일스톤 — 이 일수에 도달하면 축하 대사 (스펙 §5 확장 2026-06-16)
    public var streakMilestones: [Int] = [3, 7, 14, 30, 50, 100]

    // 심야(밤샘) 시간대 — 이 시각에 세션을 시작하면 걱정하는 인사 (로컬 시 기준)
    public var lateNightHours: Set<Int> = [0, 1, 2, 3, 4]

    // 주말 요일(그레고리력: 일=1, 토=7) — 주말 세션 시작 시 전용 인사
    public var weekendWeekdays: Set<Int> = [1, 7]

    // 누적 작업(Stop) 마일스톤 — 이 횟수에 도달하면 축하 대사
    public var workMilestones: Set<Int> = [100, 500, 1000, 5000, 10000]

    // 펫 일지 최대 보관 항목 수 — 초과 시 오래된 것부터 버린다
    public var petLogMaxEntries: Int = 50

    // 일별 작업 기록 보관 일수 — 초과 시 오래된 날부터 버린다
    public var dailyHistoryMaxDays: Int = 120

    // 이보다 오래된 이벤트는 '밀린 기록'으로 본다 — 통계에만 반영하고 급식·대사는 하지 않는다.
    // 앱이 꺼져 있던 동안 펫 시간도 멈춰 있었으므로, 몰아서 먹이면 한 번에 여러 번 졸업해 버린다.
    public var backlogStaleSeconds: TimeInterval = 600

    // 오늘의 미션
    public var missionsPerDay: Int = 3
    public var missionMoodReward: Double = 5          // 미션 1개 달성 시 기분
    public var allMissionsBonusExp: Int = 20          // 하루치 전부 달성 보너스
    public var missionTemplates: [MissionTemplate] = [
        MissionTemplate(kind: .stops, targets: [5, 10, 20], baseRewardExp: 10),
        MissionTemplate(kind: .toolUses, targets: [30, 60, 120], baseRewardExp: 10),
        MissionTemplate(kind: .prompts, targets: [5, 10], baseRewardExp: 8),
        MissionTemplate(kind: .pets, targets: [3, 5], baseRewardExp: 6),
        MissionTemplate(kind: .talks, targets: [1, 3], baseRewardExp: 6),
        MissionTemplate(kind: .manualFeed, targets: [1], baseRewardExp: 6),
    ]

    // 황금 변종 확률 — 새 알을 뽑을 때마다 이 확률로 희귀 색이 된다 (부화 때 공개)
    public var goldenVariantChance: Double = 0.04

    public static let `default` = GameConfig()
    public init() {}

    // 레벨 n → n+1 에 필요한 EXP (스펙 §5: 10 × n)
    public func expToNextLevel(from level: Int) -> Int { 10 * level }
}
