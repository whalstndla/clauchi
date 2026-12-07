import Foundation

// 토스트 표시 시간 — 글이 길수록 오래 보여준다 (순수 계산)
public enum ToastTiming {
    public static let minimumSeconds: Double = 4
    public static let maximumSeconds: Double = 9
    public static let baseSeconds: Double = 2.5
    public static let secondsPerCharacter: Double = 0.09

    public static func displaySeconds(for text: String) -> Double {
        let estimated = baseSeconds + Double(text.count) * secondsPerCharacter
        return min(maximumSeconds, max(minimumSeconds, estimated))
    }
}
