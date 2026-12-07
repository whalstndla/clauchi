import SwiftUI
import ClauchiCore

// 12지 도감 — 그리드 ↔ 상세 화면 전환 컨테이너 (스펙 §7 + 2026-06-16)
struct CollectionView: View {
    @Bindable var model: AppModel
    @State private var detailSpecies: Species?

    var body: some View {
        if let species = detailSpecies {
            CollectionDetailView(model: model, species: species) {
                detailSpecies = nil
            }
        } else {
            CollectionGridView(model: model) { species in
                detailSpecies = species
            }
        }
    }
}

// MARK: - 그리드 + 통계 헤더

// 완성 ⭐ / 사망 🪦 / 현재 🐣 / 미발견 ? — 발견된 칸만 탭 가능
private struct CollectionGridView: View {
    @Bindable var model: AppModel
    let onSelect: (Species) -> Void

    var body: some View {
        let records = model.engine.state.collection
        let currentSpecies = model.engine.state.pet.species
        let currentStage = model.engine.state.pet.stage
        let currentPersonality = model.engine.state.pet.personality
        let stats = CollectionStats(records: records)

        VStack(spacing: 8) {
            // 완성도 요약 — 글자 레이블을 붙여 한눈에 읽히게. 누적 기록은 '오늘' 탭에 있다
            HStack(spacing: 6) {
                statBadge("⭐ 졸업", "\(stats.completedSpecies)/\(stats.totalSpecies)종",
                          "도감 완성 — 졸업시킨 종 수 / 전체 12종")
                statBadge("🎨 색", "\(stats.collectedVariants)/\(stats.totalVariants)",
                          "색 변종 수집 — 같은 종을 다시 졸업시키면 새로운 색이 나와요")
                statBadge("🪦", "\(stats.totalDeaths)",
                          "굶어서 떠나보낸 펫 수")
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4),
                      spacing: 6) {
                ForEach(Species.allCases, id: \.rawValue) { species in
                    let graduated = records.contains { $0.species == species && $0.result == .graduated }
                    let died = records.contains { $0.species == species && $0.result == .died }
                    let isCurrent = species == currentSpecies && currentStage != .egg
                    let isDiscovered = graduated || died || isCurrent

                    Button {
                        if isDiscovered { onSelect(species) }
                    } label: {
                        cell(species: species, graduated: graduated, died: died,
                             isCurrent: isCurrent,
                             personality: cellPersonality(for: species, isCurrent: isCurrent,
                                                          current: currentPersonality,
                                                          records: records))
                    }
                    .buttonStyle(.plain)
                    .disabled(!isDiscovered)
                    .accessibilityLabel(isDiscovered ? "\(species.koreanName) 기록 보기" : "아직 만나지 못한 종")
                }
            }
        }
    }

    private func statBadge(_ icon: String, _ value: String, _ help: String) -> some View {
        HStack(spacing: 4) {
            Text(icon)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(CuteTheme.cream)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(CuteTheme.slot.opacity(0.6)))
        .help(help)   // 마우스 오버 시 설명 툴팁
    }

    @ViewBuilder
    private func cell(species: Species, graduated: Bool, died: Bool,
                      isCurrent: Bool, personality: Personality?) -> some View {
        VStack(spacing: 4) {
            // 지금 키우는 중인 칸은 그 펫의 실제 색(변종)으로 보여준다
            CollectionSprite(species: species, graduated: graduated,
                             died: died, isCurrent: isCurrent,
                             variant: isCurrent && !graduated
                                ? model.engine.state.pet.visibleVariant : .normal)
            Text(badge(graduated: graduated, died: died, isCurrent: isCurrent,
                       name: species.koreanName))
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
            if let personality, graduated || died || isCurrent {
                Text(personality.koreanName)
                    .font(.system(size: 8, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10).fill(CuteTheme.slot.opacity(0.6)))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(graduated ? CuteTheme.yellow.opacity(0.7) : .clear,
                              lineWidth: 1.5))
        .opacity(graduated || died || isCurrent ? 1 : 0.55)
    }

    private func badge(graduated: Bool, died: Bool, isCurrent: Bool, name: String) -> String {
        if graduated { return "⭐ \(name)" }
        if isCurrent { return "🐣 \(name)" }
        if died { return "🪦 \(name)" }
        return "???"
    }

    // 칸에 표시할 성격 — 현재 펫이면 현재 성격, 아니면 그 종의 가장 최근 기록 성격
    private func cellPersonality(for species: Species, isCurrent: Bool,
                                 current: Personality,
                                 records: [CollectionRecord]) -> Personality? {
        if isCurrent { return current }
        return records.last(where: { $0.species == species })?.personality
    }
}

// MARK: - 종 상세 화면

// 요약 헤더 + 기록 리스트 + 뒤로가기. 현재 그 종을 키우는 중이면 맨 위 '현재' 카드
private struct CollectionDetailView: View {
    @Bindable var model: AppModel
    let species: Species
    let onBack: () -> Void

    var body: some View {
        let records = model.engine.state.collection
            .filter { $0.species == species }
            .sorted { $0.endedAt > $1.endedAt }   // 최신순
        let summary = SpeciesSummary(species: species, records: records)
        let pet = model.engine.state.pet
        let isCurrent = pet.species == species && pet.stage != .egg

        VStack(spacing: 10) {
            // 뒤로가기
            HStack {
                Button(action: onBack) {
                    Text("← 도감")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(CuteTheme.yellow)
                }
                .buttonStyle(.plain)
                Spacer()
            }

            // 요약 헤더 — 스프라이트 + 종 이름 + 집계
            HStack(spacing: 10) {
                CollectionSprite(species: species,
                                 graduated: summary.graduatedCount > 0,
                                 died: summary.diedCount > 0, isCurrent: isCurrent)
                VStack(alignment: .leading, spacing: 3) {
                    Text(species.koreanName)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("키운 횟수 \(summary.raisedCount) · ⭐\(summary.graduatedCount) · 🪦\(summary.diedCount)")
                        .font(.system(size: 9, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                    Text("최고 Lv.\(summary.bestLevel) · 총 \(summary.totalDaysLived)일")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(CuteTheme.cream.opacity(0.7))
                }
                Spacer()
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(CuteTheme.slot.opacity(0.6)))

            variantRow(summary: summary)

            // 기록 리스트 (현재 카드 + 생애 기록) — 스크롤은 패널 외부 ScrollView가 담당
            VStack(spacing: 6) {
                if isCurrent {
                    currentCard(pet: pet)
                }
                ForEach(records.indices, id: \.self) { index in
                    recordRow(records[index])
                }
                if records.isEmpty && !isCurrent {
                    Text("아직 생애 기록이 없어요")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                        .padding(.vertical, 8)
                }
            }
        }
    }

    // 색 변종 수집 현황 — 졸업시킨 색은 그 색의 스프라이트로, 아직이면 어둡게
    private func variantRow(summary: SpeciesSummary) -> some View {
        HStack(spacing: 6) {
            ForEach(PetVariant.allCases, id: \.rawValue) { variant in
                let collected = summary.graduatedVariants.contains(variant)
                VStack(spacing: 2) {
                    if let grid = SpriteLibrary.spriteSet(for: species, stage: .adult).large[.happy] {
                        Image(nsImage: SpriteImageFactory.image(
                            for: grid, cacheKey: "L-\(species.rawValue)-adult-happy",
                            variant: variant))
                            .resizable()
                            .interpolation(.none)
                            .frame(width: 30, height: 30)
                            .saturation(collected ? 1 : 0)
                            .opacity(collected ? 1 : 0.3)
                    }
                    Text(variant.koreanName)
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(collected ? 0.9 : 0.5))
                }
                .frame(maxWidth: .infinity)
                .help(collected ? "\(variant.koreanName) 색 졸업 완료" : "\(variant.koreanName) 색 — 아직 졸업시키지 못했어요")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(variant.koreanName) 색 \(collected ? "수집함" : "미수집")")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 12).fill(CuteTheme.slot.opacity(0.6)))
    }

    // 현재 키우는 중인 개체 카드
    private func currentCard(pet: PetState) -> some View {
        let days = max(0, Calendar.current.dateComponents([.day],
                       from: pet.bornAt, to: Date()).day ?? 0)
        return HStack(spacing: 8) {
            Text("🐣").font(.system(size: 14))
            VStack(alignment: .leading, spacing: 2) {
                Text("현재 · \(pet.displayName)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Lv.\(pet.level) · \(days)일째 · \(pet.personality.koreanName)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(CuteTheme.green.opacity(0.8))
            }
            Spacer()
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10)
            .strokeBorder(CuteTheme.green.opacity(0.5), lineWidth: 1))
    }

    // 한 건의 생애 기록 행
    private func recordRow(_ record: CollectionRecord) -> some View {
        HStack(spacing: 8) {
            Text(record.result == .graduated ? "⭐" : "🪦").font(.system(size: 13))
            VStack(alignment: .leading, spacing: 2) {
                Text(record.customName ?? species.koreanName)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                HStack(spacing: 6) {
                    Text("Lv.\(record.finalLevel) · \(record.daysLived)일")
                    if let personality = record.personality {
                        Text("· \(personality.koreanName)")
                    }
                    if record.resolvedVariant != .normal {
                        Text("· \(record.resolvedVariant.badge)\(record.resolvedVariant.koreanName)")
                    }
                }
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
            Text(Self.dateFormatter.string(from: record.endedAt))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(CuteTheme.slot.opacity(0.5)))
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.M.d"
        return formatter
    }()
}

// MARK: - 공용 스프라이트

// 도감 칸·상세 헤더 공용 — 구현된 종이면 성체 스프라이트, 아니면 🪦/? 폴백
private struct CollectionSprite: View {
    let species: Species
    let graduated: Bool
    let died: Bool
    let isCurrent: Bool
    var variant: PetVariant = .normal

    var body: some View {
        if (graduated || isCurrent),
           SpriteLibrary.implementedSpecies.contains(species),
           let grid = SpriteLibrary.spriteSet(for: species, stage: .adult).large[.happy] {
            Image(nsImage: SpriteImageFactory.image(
                for: grid, cacheKey: "L-\(species.rawValue)-adult-happy", variant: variant))
                .resizable()
                .interpolation(.none)
                .frame(width: 40, height: 40)
                .saturation(isCurrent && !graduated ? 0.6 : 1)
        } else {
            Text(died ? "🪦" : "?")
                .font(.title2)
                .foregroundStyle(.gray)
                .frame(width: 40, height: 40)
        }
    }
}
