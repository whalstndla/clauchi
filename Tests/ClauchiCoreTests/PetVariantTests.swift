import Foundation
import Testing
@testable import ClauchiCore

@Test func generationVariantFollowsGraduationCount() {
    #expect(PetVariant.forGeneration(graduatedCount: 0) == .normal)
    #expect(PetVariant.forGeneration(graduatedCount: 1) == .sakura)
    #expect(PetVariant.forGeneration(graduatedCount: 2) == .midnight)
    #expect(PetVariant.forGeneration(graduatedCount: 3) == .aurora)
    #expect(PetVariant.forGeneration(graduatedCount: 4) == .sakura)   // 순환
}

private func graduated(_ species: Species) -> CollectionRecord {
    CollectionRecord(species: species, result: .graduated, daysLived: 3, finalLevel: 30,
                     endedAt: TestSupport.weekday9am)
}

@Test func firstRoundEggIsNormalColor() {
    let pet = PetEngine.newEgg(collection: [], pool: [.rat, .ox],
                               now: TestSupport.weekday9am, random: { 0 })
    #expect(pet.variant == .normal)
}

// 전 종 졸업 후 다시 도는 회차에는 색 변종으로 태어난다
@Test func secondRoundEggGetsGenerationVariant() {
    let pet = PetEngine.newEgg(collection: [graduated(.rat), graduated(.ox)], pool: [.rat, .ox],
                               now: TestSupport.weekday9am, random: { 0 })
    #expect(pet.variant == .sakura)
}

// 졸업 횟수가 가장 적은 종부터 뽑는다 — 회차가 고르게 진행되게
@Test func newEggPrefersSpeciesWithFewestGraduations() {
    let collection = [graduated(.rat), graduated(.rat), graduated(.ox)]
    let pet = PetEngine.newEgg(collection: collection, pool: [.rat, .ox],
                               now: TestSupport.weekday9am, random: { 0 })
    #expect(pet.species == .ox)
    #expect(pet.variant == .sakura)
}

@Test func goldenVariantAppearsOnlyWhenRollIsHighEnough() {
    let lucky = PetEngine.newEgg(collection: [], pool: [.rat], now: TestSupport.weekday9am,
                                 random: { 0.99 }, goldenChance: 0.04)
    let unlucky = PetEngine.newEgg(collection: [], pool: [.rat], now: TestSupport.weekday9am,
                                   random: { 0.5 }, goldenChance: 0.04)
    #expect(lucky.variant == .golden)
    #expect(unlucky.variant == .normal)
}

@Test func eggHidesVariantUntilHatched() {
    var pet = PetEngine.newEgg(collection: [], pool: [.rat], now: TestSupport.weekday9am,
                               random: { 0.99 }, goldenChance: 0.04)
    #expect(pet.visibleVariant == .normal)
    pet.stage = .baby
    #expect(pet.visibleVariant == .golden)
}

@Test func rareHatchSpeaksRareLineAndRecordKeepsVariant() {
    var state = TestSupport.makeState(stage: .egg, level: 0, exp: 29)
    state.pet.variant = .golden
    let engine = TestSupport.makeEngine(state: state)
    let outputs = engine.handle(TestSupport.stopEvent(at: TestSupport.weekday9am))
    #expect(outputs.contains(.speak(.rareHatched)))
    #expect(!outputs.contains(.speak(.hatched)))

    var adultState = TestSupport.makeState(level: 10)
    adultState.pet.variant = .golden
    let adultEngine = TestSupport.makeEngine(state: adultState)
    _ = adultEngine.graduateEarly(now: TestSupport.weekday9am)
    #expect(adultEngine.state.collection.last?.variant == .golden)
}

// 재채색 — 투명·외곽선(어두운 픽셀)은 그대로, 몸 색은 바뀐다
@Test func recolorKeepsTransparentAndOutlinePixels() throws {
    let grid = try #require(PixelGrid(rows: [".ob"],
                                      palette: ["o": 0x201510FF, "b": 0xF6A85CFF]))
    let recolored = grid.recolored(for: .midnight)
    #expect(recolored.pixels[0] == 0)             // 투명 유지
    #expect(recolored.pixels[1] == 0x201510FF)    // 외곽선 유지
    #expect(recolored.pixels[2] != 0xF6A85CFF)    // 몸 색 변경
    #expect(recolored.pixels[2] & 0xFF == 0xFF)   // 불투명도 유지
    // 한밤(파랑 계열) — 파랑 성분이 빨강보다 커야 한다
    #expect((recolored.pixels[2] >> 8) & 0xFF > (recolored.pixels[2] >> 24) & 0xFF)
    #expect(grid.recolored(for: .normal) == grid)
}

@Test func collectionStatsCountDistinctGraduatedVariants() {
    var goldenRat = graduated(.rat)
    goldenRat.variant = .golden
    var deadOx = graduated(.ox)
    deadOx.result = .died
    let stats = CollectionStats(records: [graduated(.rat), graduated(.rat), goldenRat, deadOx])
    #expect(stats.collectedVariants == 2)          // 기본 쥐 + 황금 쥐 (사망은 제외)
    #expect(stats.totalVariants == 60)
    let summary = SpeciesSummary(species: .rat, records: [graduated(.rat), goldenRat])
    #expect(summary.graduatedVariants == [.normal, .golden])
}
