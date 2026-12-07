import Foundation

// 오늘의 미션 — 하루 3개, 자정에 교체. 달성하면 EXP·기분 보상 (순수 데이터, 로직은 PetEngine)
public enum MissionKind: String, Codable, CaseIterable, Equatable, Sendable {
    case stops          // Claude 작업 완료(Stop)
    case toolUses       // Claude 도구 사용
    case prompts        // 프롬프트 입력
    case pets           // 쓰다듬기
    case talks          // 말 걸기
    case manualFeed     // 직접 밥 주기

    public var icon: String {
        switch self {
        case .stops: "🏁"   // ✅는 달성 표시와 겹쳐 쓰지 않는다
        case .toolUses: "🔧"
        case .prompts: "⌨️"
        case .pets: "🤚"
        case .talks: "💬"
        case .manualFeed: "🍚"
        }
    }

    // 목표치를 넣어 만드는 미션 문구
    public func title(target: Int) -> String {
        switch self {
        case .stops: "Claude 작업 \(target)번 끝내기"
        case .toolUses: "Claude 도구 \(target)번 쓰게 하기"
        case .prompts: "프롬프트 \(target)번 보내기"
        case .pets: "\(target)번 쓰다듬기"
        case .talks: "펫에게 \(target)번 말 걸기"
        case .manualFeed: "직접 밥 \(target)번 주기"
        }
    }

    // 알 단계에서도 진행할 수 있는 미션인가 (알은 쓰다듬기·말걸기·밥주기에 반응하지 않는다)
    public var availableForEgg: Bool {
        switch self {
        case .stops, .toolUses, .prompts: true
        case .pets, .talks, .manualFeed: false
        }
    }
}

// 미션 종류별 난이도 표 — 목표치가 클수록 보상도 크다 (GameConfig에서 튜닝)
public struct MissionTemplate: Codable, Equatable, Sendable {
    public var kind: MissionKind
    public var targets: [Int]        // 난이도별 목표치 (쉬움 → 어려움)
    public var baseRewardExp: Int    // 보상 EXP = base × (난이도 순번 + 1)
    public init(kind: MissionKind, targets: [Int], baseRewardExp: Int) {
        self.kind = kind; self.targets = targets; self.baseRewardExp = baseRewardExp
    }
}

public struct DailyMission: Codable, Equatable, Sendable {
    public var kind: MissionKind
    public var target: Int
    public var progress: Int
    public var rewardExp: Int
    public init(kind: MissionKind, target: Int, progress: Int = 0, rewardExp: Int) {
        self.kind = kind; self.target = target; self.progress = progress
        self.rewardExp = rewardExp
    }
    public var isComplete: Bool { progress >= target }
    public var title: String { kind.title(target: target) }
}

public struct DailyMissions: Codable, Equatable, Sendable {
    public var day: Date               // 이 미션 세트가 속한 '날'(startOfDay)
    public var items: [DailyMission]
    public var bonusGranted: Bool      // 전부 달성 보너스 지급 여부
    public init(day: Date, items: [DailyMission], bonusGranted: Bool = false) {
        self.day = day; self.items = items; self.bonusGranted = bonusGranted
    }
    public var completedCount: Int { items.filter(\.isComplete).count }
    public var allComplete: Bool { !items.isEmpty && completedCount == items.count }

    // 하루치 미션 뽑기 — 종류가 겹치지 않게 count개, 난이도는 랜덤 (주입된 random으로 결정적)
    public static func generate(day: Date, templates: [MissionTemplate], count: Int,
                                forEgg: Bool, random: () -> Double) -> DailyMissions {
        var candidates = templates.filter { !$0.targets.isEmpty && (!forEgg || $0.kind.availableForEgg) }
        var picked: [DailyMission] = []
        while picked.count < count, !candidates.isEmpty {
            let index = min(Int(random() * Double(candidates.count)), candidates.count - 1)
            let template = candidates.remove(at: index)
            let tier = min(Int(random() * Double(template.targets.count)),
                           template.targets.count - 1)
            picked.append(DailyMission(kind: template.kind, target: template.targets[tier],
                                       rewardExp: template.baseRewardExp * (tier + 1)))
        }
        return DailyMissions(day: day, items: picked)
    }
}
