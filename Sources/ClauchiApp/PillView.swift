import SwiftUI
import ClauchiCore

// 노치를 감싸는 알약 (스펙 §7 — B형 상시 표시)
struct PillView: View {
    @Bindable var model: AppModel

    var body: some View {
        let pet = model.engine.state.pet
        let spriteSet = SpriteLibrary.spriteSet(for: pet.species, stage: pet.stage)
        let frames = spriteSet.frames(for: model.visualState)
        let frame = frames.isEmpty ? nil : frames[(model.frameIndex / 2) % frames.count]
        let indicator = model.pillIndicator

        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black)
            HStack(spacing: 8) {
                if let frame {
                    Image(nsImage: SpriteImageFactory.image(
                        for: frame,
                        cacheKey: spriteCacheKey(pet: pet, frames: frames),
                        variant: pet.visibleVariant))
                        .resizable()
                        .interpolation(.none)
                        .frame(width: 28, height: 28)
                }
                Spacer()
                if model.isHovering {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(hoverTitle(pet: pet, indicator: indicator))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(hoverTitleColor(indicator))
                            .lineLimit(1)
                        TinyBar(value: pet.satiety, total: 100, color: CuteTheme.green)
                            .frame(width: 64)
                        TinyBar(value: pet.mood, total: 100, color: CuteTheme.pink)
                            .frame(width: 64)
                    }
                }
                PillIndicatorView(indicator: indicator, blinkOn: model.frameIndex % 2 == 0)
            }
            .padding(.horizontal, 12)
        }
        .onHover { hovering in model.isHovering = hovering }
        .onTapGesture { model.isPanelOpen.toggle() }
        .help(indicator.summary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Clauchi \(petTitle(pet)). \(indicator.summary)")
        .accessibilityAddTraits(.isButton)
    }

    private func spriteCacheKey(pet: PetState, frames: [PixelGrid]) -> String {
        "\(pet.species.rawValue)-\(pet.stage.rawValue)-\(model.visualState.rawValue)-\((model.frameIndex / 2) % max(frames.count, 1))"
    }

    private func petTitle(_ pet: PetState) -> String {
        pet.stage == .egg ? "??? 의 알" : "\(pet.displayName) Lv.\(pet.level)"
    }

    // 호버 시 첫 줄 — 허락 대기 중이면 펫 이름 대신 어느 프로젝트가 기다리는지 알려준다
    private func hoverTitle(pet: PetState, indicator: PillIndicator) -> String {
        if case .waiting(_, let projectName) = indicator { return "⏳ \(projectName) 대기 중" }
        return petTitle(pet)
    }

    private func hoverTitleColor(_ indicator: PillIndicator) -> Color {
        if case .waiting = indicator { return CuteTheme.yellow }
        return CuteTheme.cream
    }
}

// 알약 오른쪽 상태 표시 — 색만으로 구분하지 않도록 모양(기호)도 함께 바꾼다
struct PillIndicatorView: View {
    let indicator: PillIndicator
    let blinkOn: Bool

    private struct Style {
        let color: Color
        let symbol: String?     // nil이면 점만
        let blinks: Bool
    }

    private var style: Style {
        switch indicator {
        case .waiting: Style(color: CuteTheme.yellow, symbol: "!", blinks: true)
        case .critical: Style(color: .red, symbol: "!", blinks: true)
        case .hungry: Style(color: .orange, symbol: nil, blinks: false)
        case .working: Style(color: CuteTheme.green, symbol: nil, blinks: true)
        case .done: Style(color: CuteTheme.green, symbol: "✓", blinks: false)
        case .idle: Style(color: Color(white: 0.45), symbol: nil, blinks: false)
        }
    }

    private var count: Int {
        switch indicator {
        case .waiting(let count, _), .working(let count): count
        case .critical, .hungry, .done, .idle: 1
        }
    }

    var body: some View {
        let style = style
        HStack(spacing: 2) {
            if let symbol = style.symbol {
                Text(symbol)
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: 13, height: 13)
                    .background(Circle().fill(style.color))
            } else {
                Circle().fill(style.color).frame(width: 7, height: 7)
            }
            if count > 1 {
                Text("\(count)")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(style.color)
            }
        }
        .opacity(style.blinks && !blinkOn ? 0.35 : 1)
    }
}
