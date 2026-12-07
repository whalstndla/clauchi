import SwiftUI
import ClauchiCore

// '오늘' 탭 — 지금 Claude 세션 현황, 오늘의 미션, 최근 작업 기록, 누적 기록
struct TodayView: View {
    @Bindable var model: AppModel

    var body: some View {
        // 엔진 상태는 관찰 대상이 아니다 — 틱 신호를 읽어 미션 진행·기록을 실시간으로 갱신한다
        let _ = model.frameIndex
        let state = model.engine.state
        VStack(spacing: 8) {
            sessionsCard
            missionsCard(state.missions)
            historyCard(state)
            recordsCard(state)
        }
    }

    // MARK: - 세션 현황

    private struct StatusStyle {
        let label: String
        let color: Color
        let symbol: String
    }

    private static func style(for status: SessionStatus) -> StatusStyle {
        switch status {
        case .waiting: StatusStyle(label: "허락 대기", color: CuteTheme.yellow, symbol: "⏳")
        case .working: StatusStyle(label: "작업 중", color: CuteTheme.green, symbol: "⚙️")
        case .done: StatusStyle(label: "완료", color: CuteTheme.cream, symbol: "✅")
        case .idle: StatusStyle(label: "대기", color: Color(white: 0.6), symbol: "💤")
        }
    }

    private var sessionsCard: some View {
        SectionCard(title: "🖥️ 지금 Claude 세션",
                    trailing: model.sessions.isEmpty ? nil : "\(model.sessions.count)개") {
            if model.sessions.isEmpty {
                Text("열려 있는 세션이 없어요. Claude Code를 쓰면 여기에 상태가 보여요.")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(model.sessions) { session in
                    let style = Self.style(for: session.status)
                    HStack(spacing: 6) {
                        Text(style.symbol).font(.system(size: 11)).accessibilityHidden(true)
                        Text(session.projectName)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(style.label)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(style.color)
                        Text(Self.relativeTime(from: session.lastEventAt, to: model.clock.now()))
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 44, alignment: .trailing)
                    }
                    .help(session.workingDirectory ?? session.projectName)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    static func relativeTime(from date: Date, to now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(seconds / 60)분 전" }
        return "\(seconds / 3600)시간 전"
    }

    // MARK: - 오늘의 미션

    private func missionsCard(_ missions: DailyMissions?) -> some View {
        let items = missions?.items ?? []
        let completed = missions?.completedCount ?? 0
        return SectionCard(title: "🎯 오늘의 미션",
                           trailing: items.isEmpty ? nil : "\(completed)/\(items.count)") {
            if items.isEmpty {
                Text("미션을 준비하고 있어요...")
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(items.indices, id: \.self) { index in
                    missionRow(items[index])
                }
                Text(missions?.allComplete == true
                     ? "전부 달성! 보너스 EXP +\(model.engine.config.allMissionsBonusExp) 받았어요 🎉"
                     : "전부 달성하면 보너스 EXP +\(model.engine.config.allMissionsBonusExp)")
                    .font(.system(size: 9, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func missionRow(_ mission: DailyMission) -> some View {
        HStack(spacing: 6) {
            Text(mission.isComplete ? "✅" : mission.kind.icon)
                .font(.system(size: 11)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(mission.title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(mission.isComplete ? 0.55 : 0.95))
                    .strikethrough(mission.isComplete)
                    .lineLimit(1)
                TinyBar(value: Double(min(mission.progress, mission.target)),
                        total: Double(mission.target),
                        color: mission.isComplete ? CuteTheme.green : CuteTheme.yellow)
            }
            Text("\(min(mission.progress, mission.target))/\(mission.target)")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 44, alignment: .trailing)
            Text("+\(mission.rewardExp)")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(mission.isComplete ? .white.opacity(0.4) : CuteTheme.yellow)
                .frame(width: 26, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(mission.title), \(mission.progress) / \(mission.target), 보상 경험치 \(mission.rewardExp)")
    }

    // MARK: - 최근 작업 기록 (잔디)

    static let historyWeeks = 12
    // 작업량 비율(그날 ÷ 기간 최고) 하한 → 칸 진하기. 내림차순으로 첫 충족 항목 선택
    private static let intensityLevels: [(minimumRatio: Double, opacity: Double)] = [
        (0.75, 1.0), (0.5, 0.75), (0.25, 0.5), (0.0, 0.3),
    ]

    private static func cellColor(count: Int, peak: Int) -> Color {
        guard count > 0, peak > 0 else { return CuteTheme.slot }
        let ratio = Double(count) / Double(peak)
        let opacity = intensityLevels.first { ratio >= $0.minimumRatio }?.opacity ?? 0.3
        return CuteTheme.green.opacity(opacity)
    }

    private func historyCard(_ state: GameState) -> some View {
        let days = DailyHistory.recentDays(state.dailyStops, days: Self.historyWeeks * 7,
                                           endingAt: model.clock.now(), calendar: .current)
        let peak = days.map(\.count).max() ?? 0
        let total = days.reduce(0) { $0 + $1.count }
        let weeks = stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
        return SectionCard(title: "🌱 최근 \(Self.historyWeeks)주 작업", trailing: "합계 \(total)") {
            HStack(spacing: 3) {
                ForEach(weeks.indices, id: \.self) { weekIndex in
                    VStack(spacing: 3) {
                        ForEach(weeks[weekIndex]) { day in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Self.cellColor(count: day.count, peak: peak))
                                .frame(height: 9)
                                .help("\(Self.dayFormatter.string(from: day.date)) · 작업 \(day.count)회")
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("최근 \(Self.historyWeeks)주 작업 합계 \(total)회, 하루 최고 \(peak)회")
            HStack(spacing: 10) {
                Text("오늘 \(state.todayStops)회")
                Text("하루 최고 \(peak)회")
                Text("🔥 \(state.streakDays)일 연속")
            }
            .font(.system(size: 9, design: .rounded))
            .foregroundStyle(.white.opacity(0.7))
        }
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "M월 d일"
        return formatter
    }()

    // MARK: - 누적 기록

    private func recordsCard(_ state: GameState) -> some View {
        let stats = CollectionStats(records: state.collection)
        let records: [(icon: String, label: String, value: String)] = [
            ("⌨️", "누적 작업", "\(state.lifetimeStops)회"),
            ("🎯", "미션 달성", "\(state.lifetimeMissions)개"),
            ("🤚", "쓰다듬기", "\(state.lifetimePets)번"),
            ("💬", "말 걸기", "\(state.lifetimeTalks)번"),
            ("🍚", "직접 밥 주기", "\(state.lifetimeManualFeeds)번"),
            ("📅", "함께한 날", "\(stats.totalDaysLived)일"),
        ]
        return SectionCard(title: "🏅 \(PlayerTitle.title(forLifetimeStops: state.lifetimeStops))") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2),
                      spacing: 6) {
                ForEach(records, id: \.label) { record in
                    HStack(spacing: 5) {
                        Text(record.icon).font(.system(size: 10)).accessibilityHidden(true)
                        Text(record.label)
                            .font(.system(size: 10, design: .rounded))
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer(minLength: 2)
                        Text(record.value)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(CuteTheme.cream)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
