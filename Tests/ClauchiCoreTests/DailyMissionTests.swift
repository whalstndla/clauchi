import Foundation
import Testing
@testable import ClauchiCore

private var missionConfig: GameConfig {
    var config = GameConfig()
    config.goldenVariantChance = 0
    return config
}

@Test func generatedMissionsHaveDistinctKinds() {
    let missions = DailyMissions.generate(day: TestSupport.weekday9am,
                                          templates: GameConfig.default.missionTemplates,
                                          count: 3, forEgg: false, random: { 0.5 })
    #expect(missions.items.count == 3)
    #expect(Set(missions.items.map(\.kind)).count == 3)
    #expect(missions.items.allSatisfy { $0.progress == 0 && $0.rewardExp > 0 })
}

// 알은 쓰다듬기·말걸기·밥주기에 반응하지 않으므로 그런 미션은 뽑지 않는다
@Test func eggMissionsOnlyUseKindsAnEggCanProgress() {
    for roll in [0.0, 0.3, 0.6, 0.99] {
        let missions = DailyMissions.generate(day: TestSupport.weekday9am,
                                              templates: GameConfig.default.missionTemplates,
                                              count: 3, forEgg: true, random: { roll })
        #expect(missions.items.allSatisfy { $0.kind.availableForEgg })
    }
}

@Test func harderTierGivesBiggerReward() {
    let template = MissionTemplate(kind: .stops, targets: [5, 10, 20], baseRewardExp: 10)
    let easy = DailyMissions.generate(day: TestSupport.weekday9am, templates: [template],
                                      count: 1, forEgg: false, random: { 0 })
    let hard = DailyMissions.generate(day: TestSupport.weekday9am, templates: [template],
                                      count: 1, forEgg: false, random: { 0.99 })
    #expect(easy.items.first?.target == 5)
    #expect(easy.items.first?.rewardExp == 10)
    #expect(hard.items.first?.target == 20)
    #expect(hard.items.first?.rewardExp == 30)
}

// random 0 → 첫 미션은 '작업 5번'(보상 10). 5번째 Stop에서 달성 보상이 들어온다
@Test func completingMissionGrantsExpAndMoodOnce() {
    let engine = TestSupport.makeEngine(state: TestSupport.makeState(satiety: 50, level: 15),
                                        config: missionConfig)
    let start = TestSupport.weekday9am
    var outputs: [EngineOutput] = []
    for index in 0..<5 {
        outputs = engine.handle(TestSupport.stopEvent(at: start.addingTimeInterval(Double(index) * 40)))
    }
    #expect(outputs.contains(.missionCompleted(.stops)))
    #expect(outputs.contains(.speak(.missionComplete)))
    #expect(engine.state.pet.exp == 5 * 5 + 10)     // Stop 5회 + 미션 보상
    #expect(engine.state.lifetimeMissions == 1)
    #expect(engine.state.missions?.completedCount == 1)

    // 달성 뒤 추가 Stop은 보상을 다시 주지 않는다
    let after = engine.handle(TestSupport.stopEvent(at: start.addingTimeInterval(400)))
    #expect(!after.contains(.missionCompleted(.stops)))
    #expect(engine.state.pet.exp == 6 * 5 + 10)
}

@Test func finishingEveryMissionGrantsBonusOnce() {
    var config = missionConfig
    config.missionsPerDay = 2
    config.missionTemplates = [
        MissionTemplate(kind: .pets, targets: [1], baseRewardExp: 6),
        MissionTemplate(kind: .manualFeed, targets: [1], baseRewardExp: 6),
    ]
    let engine = TestSupport.makeEngine(state: TestSupport.makeState(satiety: 50, level: 15),
                                        config: config, random: { 0.99 })
    let now = TestSupport.weekday9am
    let petOutputs = engine.petPet(now: now)
    #expect(petOutputs.contains(.speak(.missionComplete)))
    let feedOutputs = engine.manualFeed(now: now)
    #expect(feedOutputs.contains(.speak(.allMissionsComplete)))
    #expect(engine.state.missions?.bonusGranted == true)
    #expect(engine.state.pet.exp == 6 + 6 + config.allMissionsBonusExp)
}

@Test func missionsResetOnNewDayButNotForOlderEvents() {
    let engine = TestSupport.makeEngine(config: missionConfig)
    let dayOne = TestSupport.weekday9am
    _ = engine.handle(TestSupport.stopEvent(at: dayOne))
    #expect(engine.state.missions?.items.first?.progress == 1)

    // 과거 시각의 이벤트는 미션 세트를 되돌리지 않는다
    _ = engine.handle(TestSupport.stopEvent(at: dayOne.addingTimeInterval(-86_400)))
    #expect(engine.state.missions?.day == TestSupport.utcCalendar.startOfDay(for: dayOne))

    let dayTwo = dayOne.addingTimeInterval(86_400)
    _ = engine.handle(TestSupport.stopEvent(at: dayTwo))
    #expect(engine.state.missions?.day == TestSupport.utcCalendar.startOfDay(for: dayTwo))
    #expect(engine.state.missions?.items.first?.progress == 1)
}

@Test func talkCountsTowardMissionAndLifetime() {
    var config = missionConfig
    config.missionsPerDay = 1
    config.missionTemplates = [MissionTemplate(kind: .talks, targets: [1], baseRewardExp: 6)]
    let engine = TestSupport.makeEngine(config: config)
    let outputs = engine.recordTalk(now: TestSupport.weekday9am)
    #expect(outputs.contains(.missionCompleted(.talks)))
    #expect(engine.state.lifetimeTalks == 1)

    let eggEngine = TestSupport.makeEngine(state: TestSupport.makeState(stage: .egg, level: 0),
                                           config: config)
    #expect(eggEngine.recordTalk(now: TestSupport.weekday9am).isEmpty)
    #expect(eggEngine.state.lifetimeTalks == 0)
}

@Test func missionsDisabledWhenCountIsZero() {
    let engine = TestSupport.makeEngine()   // quietConfig
    _ = engine.handle(TestSupport.stopEvent(at: TestSupport.weekday9am))
    _ = engine.tick(now: TestSupport.weekday9am)
    #expect(engine.state.missions == nil)
}
