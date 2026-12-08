import Foundation

// 날짜별 작업 기록 — 키 생성과 최근 N일 조회 (순수 계산)
public enum DailyHistory {
    public struct Day: Equatable, Sendable, Identifiable {
        public let date: Date     // 그 날의 startOfDay
        public let count: Int
        public var id: Date { date }
    }

    public static func key(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d",
                      components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    // endingAt이 속한 날을 마지막으로 하는 최근 days일 (오래된 날 → 최근 순, 기록 없는 날은 0)
    public static func recentDays(_ dailyStops: [String: Int], days: Int,
                                  endingAt: Date, calendar: Calendar) -> [Day] {
        let today = calendar.startOfDay(for: endingAt)
        return (0..<max(0, days)).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return Day(date: date, count: dailyStops[key(for: date, calendar: calendar)] ?? 0)
        }
    }

    // 보관 상한을 넘는 오래된 날짜를 버린다 (키가 yyyy-MM-dd라 문자열 정렬 = 날짜 정렬)
    public static func trimmed(_ dailyStops: [String: Int], maxDays: Int) -> [String: Int] {
        guard dailyStops.count > maxDays else { return dailyStops }
        let keep = Set(dailyStops.keys.sorted().suffix(maxDays))
        return dailyStops.filter { keep.contains($0.key) }
    }
}
