import SwiftUI
import ClauchiCore

struct ToastView: View {
    let toast: ToastPresenter.Toast
    let isDetached: Bool            // 노치에서 떨어져 떠 있는 형태(외장 모니터)면 네 모서리를 모두 둥글게
    let onTap: () -> Void
    let onHover: (Bool) -> Void

    static let spriteSize: CGFloat = 48
    static let spacing: CGFloat = 12
    static let horizontalPadding: CGFloat = 14
    static let verticalPadding: CGFloat = 12

    var body: some View {
        HStack(spacing: Self.spacing) {
            if let grid = SpriteLibrary.spriteSet(for: toast.species, stage: toast.stage)
                .large[toast.expression] {
                Image(nsImage: SpriteImageFactory.image(
                    for: grid,
                    cacheKey: "L-\(toast.species.rawValue)-\(toast.stage.rawValue)-\(toast.expression.rawValue)",
                    variant: toast.variant))
                    .resizable()
                    .interpolation(.none)
                    .frame(width: Self.spriteSize, height: Self.spriteSize)
                    .accessibilityHidden(true)
            }
            Text(toast.text)
                .font(Font(ToastPresenter.textFont as CTFont))
                .foregroundStyle(CuteTheme.cream)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, Self.verticalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(CuteTheme.panelBackground))
        .overlay(shape.strokeBorder(accentColor.opacity(0.6), lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onHover(perform: onHover)
        .help("클릭하면 닫혀요")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("펫의 한마디: \(toast.text)")
    }

    private var shape: UnevenRoundedRectangle {
        let topRadius: CGFloat = isDetached ? 18 : 0
        return UnevenRoundedRectangle(topLeadingRadius: topRadius, bottomLeadingRadius: 18,
                                      bottomTrailingRadius: 18, topTrailingRadius: topRadius)
    }

    private var accentColor: Color {
        switch toast.expression {
        case .happy: CuteTheme.green
        case .sad: CuteTheme.yellow
        case .critical: CuteTheme.pink
        }
    }
}
