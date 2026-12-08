import Foundation

// 색 변종 — 외형(색)에만 영향, 게임 수치 불변. 데이터 테이블로 분리(변종 추가 시 로직 변경 없음).
// - generation 계열: 같은 종을 다시 졸업시킬수록(2회차·3회차…) 순서대로 등장
// - golden: 세대와 무관하게 낮은 확률로 등장하는 희귀 변종
public enum PetVariant: String, Codable, CaseIterable, Equatable, Sendable {
    case normal, sakura, midnight, aurora, golden

    public var koreanName: String {
        switch self {
        case .normal: "기본"
        case .sakura: "벚꽃"
        case .midnight: "한밤"
        case .aurora: "오로라"
        case .golden: "황금"
        }
    }

    // UI 배지용 아이콘
    public var badge: String {
        switch self {
        case .normal: "⚪️"
        case .sakura: "🌸"
        case .midnight: "🌙"
        case .aurora: "🌈"
        case .golden: "✨"
        }
    }

    // 스프라이트 재채색 값 — nil이면 원본 색 유지
    public var tint: VariantTint? {
        switch self {
        case .normal: nil
        case .sakura: VariantTint(hueDegrees: 338, saturationFloor: 0.34, valueScale: 1.0)
        case .midnight: VariantTint(hueDegrees: 228, saturationFloor: 0.42, valueScale: 0.82)
        case .aurora: VariantTint(hueDegrees: 162, saturationFloor: 0.38, valueScale: 1.0)
        case .golden: VariantTint(hueDegrees: 46, saturationFloor: 0.62, valueScale: 1.0)
        }
    }

    // 회차별 등장 순서 — 그 종의 졸업 횟수 1회 → 첫 항목, 2회 → 둘째 …(순환)
    public static let generationOrder: [PetVariant] = [.sakura, .midnight, .aurora]

    // 그 종을 이미 졸업시킨 횟수로 회차 변종 결정 (0회면 기본)
    public static func forGeneration(graduatedCount: Int) -> PetVariant {
        guard graduatedCount > 0 else { return .normal }
        return generationOrder[(graduatedCount - 1) % generationOrder.count]
    }
}

public struct VariantTint: Equatable, Sendable {
    public let hueDegrees: Double        // 0..<360 — 몸 색을 이 색상으로 옮긴다
    public let saturationFloor: Double   // 흰 몸(저채도) 종도 색이 보이도록 하는 최소 채도
    public let valueScale: Double        // 명도 배율 (한밤 변종은 살짝 어둡게)
}

extension PixelGrid {
    // 변종 색으로 재채색한 그리드 — 외곽선·눈 같은 어두운 픽셀과 투명 픽셀은 그대로 둔다
    public func recolored(for variant: PetVariant) -> PixelGrid {
        guard let tint = variant.tint else { return self }
        return mapPixels { Self.recolor($0, tint: tint) }
    }

    static let outlineValueThreshold = 0.38   // 이보다 어두우면 외곽선으로 보고 유지

    static func recolor(_ pixel: UInt32, tint: VariantTint) -> UInt32 {
        let alpha = pixel & 0xFF
        guard alpha != 0 else { return pixel }
        let red = Double((pixel >> 24) & 0xFF) / 255
        let green = Double((pixel >> 16) & 0xFF) / 255
        let blue = Double((pixel >> 8) & 0xFF) / 255
        let value = max(red, green, blue)
        guard value >= outlineValueThreshold else { return pixel }
        let minimum = min(red, green, blue)
        let saturation = value == 0 ? 0 : (value - minimum) / value
        // 원래 채도의 절반 + 변종 최소 채도 — 무늬의 진하고 연한 차이는 남긴다
        let newSaturation = min(1, saturation * 0.5 + tint.saturationFloor)
        let newValue = min(1, value * tint.valueScale)
        let (newRed, newGreen, newBlue) = rgb(hueDegrees: tint.hueDegrees,
                                              saturation: newSaturation, value: newValue)
        return (UInt32((newRed * 255).rounded()) << 24)
            | (UInt32((newGreen * 255).rounded()) << 16)
            | (UInt32((newBlue * 255).rounded()) << 8)
            | alpha
    }

    // HSV → RGB (각 0...1)
    static func rgb(hueDegrees: Double, saturation: Double,
                    value: Double) -> (Double, Double, Double) {
        let sector = (hueDegrees.truncatingRemainder(dividingBy: 360)) / 60
        let chroma = value * saturation
        let secondary = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let base = value - chroma
        let components: [(Double, Double, Double)] = [
            (chroma, secondary, 0), (secondary, chroma, 0), (0, chroma, secondary),
            (0, secondary, chroma), (secondary, 0, chroma), (chroma, 0, secondary),
        ]
        let (red, green, blue) = components[max(0, min(5, Int(sector)))]
        return (red + base, green + base, blue + base)
    }
}
