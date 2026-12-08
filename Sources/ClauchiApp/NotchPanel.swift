import AppKit
import SwiftUI

// 노치 주변에 떠 있는 비활성 패널 — 클릭해도 앱 포커스를 뺏지 않는다 (스펙 §7)
final class NotchPanel: NSPanel {
    // 텍스트 입력이 필요한 패널만 true — .nonactivatingPanel 스타일이라
    // 키를 받아도 다른 앱의 포커스를 뺏지 않는다 (Spotlight 방식)
    var allowsKeyboardInput = false

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        isMovable = false
        hidesOnDeactivate = false
    }
    override var canBecomeKey: Bool { allowsKeyboardInput }

    // SwiftUI 뷰를 내용으로 넣는다.
    // sizingOptions를 비우는 것이 핵심 — 기본값이면 NSHostingView가 SwiftUI의 최소 크기를
    // 창의 contentMinSize로 밀어 넣어, 지정한 프레임보다 창이 커진다(토스트가 88pt → 268pt로
    // 부풀던 버그의 원인). 창 크기는 항상 우리가 준 프레임만 따르게 한다.
    func setContent<Content: View>(_ view: Content) {
        if let host = contentView as? NSHostingView<Content> {
            host.rootView = view
            return
        }
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        contentView = host
    }
}
