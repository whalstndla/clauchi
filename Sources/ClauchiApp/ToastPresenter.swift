import AppKit
import SwiftUI
import Observation
import ClauchiCore

// C형 토스트 — 노치 아래로 등장, 글 길이에 맞춘 시간 뒤 자동 닫힘 (스펙 §7).
// 표시 순서는 ToastScheduler(순수)가 결정한다:
//  - 말걸기 응답은 큐에 쌓아 순서대로 전부 보여주고(무시 안 함),
//  - 자동 발화는 최신 하나만 합쳐 쌓이지 않게 한다. 말걸기가 자동보다 우선.
// 확장 패널이 열려 있으면 창을 띄우지 않는다 — 패널이 current를 말풍선으로 직접 그린다
// (토스트 창이 패널을 덮던 문제 방지).
@MainActor
@Observable
final class ToastPresenter {
    struct Toast: Equatable {
        let text: String
        let expression: ClauchiCore.Expression
        let species: Species
        let stage: Stage
        var variant: PetVariant = .normal
    }

    // 지금 보여주는 대사 — 확장 패널의 말풍선이 관찰한다
    private(set) var current: Toast?

    @ObservationIgnored private var scheduler = ToastScheduler<Toast>()
    @ObservationIgnored private var panel: NotchPanel?
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private var isPanelOpen = false

    static let width: CGFloat = 320
    static let minimumHeight: CGFloat = 72
    static let maximumHeight: CGFloat = 132
    // 높이 측정과 실제 렌더가 같은 글꼴을 쓰도록 한 곳에서 정의 (둥근 서체)
    static let textFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 12, weight: .semibold)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded),
              let rounded = NSFont(descriptor: descriptor, size: 12) else { return base }
        return rounded
    }()

    // isUserTalk: 사용자가 직접 건 말걸기의 응답이면 true(큐에 쌓아 모두 표시).
    func enqueue(_ toast: Toast, isUserTalk: Bool = false) {
        if scheduler.enqueue(toast, isTalk: isUserTalk) { showCurrent() }
    }

    // 현재 표시 종료 → 다음(말걸기 큐/대기 자동)으로. 없으면 닫는다.
    func dismiss() {
        if scheduler.advance() { showCurrent() } else { clear() }
    }

    // 확장 패널이 열리고 닫힐 때 호출 — 열려 있는 동안엔 창 대신 패널 말풍선으로 보여준다
    func setPanelOpen(_ open: Bool) {
        isPanelOpen = open
        guard let toast = current else { return }
        if open { hideWindow() } else { renderWindow(toast) }
    }

    // 마우스를 올려두는 동안엔 닫지 않는다 — 읽는 중에 사라지지 않게
    func setHovering(_ hovering: Bool) {
        guard let toast = current else { return }
        if hovering {
            dismissTask?.cancel()
        } else {
            scheduleDismiss(after: min(2, ToastTiming.displaySeconds(for: toast.text)))
        }
    }

    private func showCurrent() {
        guard let toast = scheduler.current else { clear(); return }
        current = toast
        if isPanelOpen { hideWindow() } else { renderWindow(toast) }
        scheduleDismiss(after: ToastTiming.displaySeconds(for: toast.text))
    }

    private func renderWindow(_ toast: Toast) {
        let placement = Self.placement(for: toast)
        let view = ToastView(toast: toast, isDetached: placement.isDetached,
                             onTap: { [weak self] in self?.dismiss() },
                             onHover: { [weak self] hovering in self?.setHovering(hovering) })
        if let panel {
            panel.setFrame(placement.frame, display: true)
            panel.setContent(view)
            return
        }
        let toastPanel = NotchPanel(contentRect: placement.frame)
        toastPanel.hasShadow = true
        toastPanel.setContent(view)
        toastPanel.alphaValue = 0
        toastPanel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            toastPanel.animator().alphaValue = 1
        }
        panel = toastPanel
    }

    private struct Placement {
        let frame: NSRect
        let isDetached: Bool   // 노치에 붙지 않고 떠 있는 형태인가
    }

    // 글 높이에 맞춘 창 크기 + 표시 화면 결정.
    // 마우스가 노치 화면 밖(외장 모니터)에 있으면 그 화면 상단에 띄워 시야 안에 둔다.
    private static func placement(for toast: Toast) -> Placement {
        let height = Self.height(for: toast.text)
        let notchScreen = AppDelegate.targetScreen()
        let mouseLocation = NSEvent.mouseLocation
        let mouseScreen = NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
        if let mouseScreen, mouseScreen != notchScreen {
            let visible = mouseScreen.visibleFrame
            return Placement(
                frame: NSRect(x: visible.midX - width / 2, y: visible.maxY - height - 8,
                              width: width, height: height),
                isDetached: true)
        }
        let barHeight = notchScreen.safeAreaInsets.top > 0 ? notchScreen.safeAreaInsets.top : 32
        return Placement(
            frame: NSRect(x: notchScreen.frame.midX - width / 2,
                          y: notchScreen.frame.maxY - barHeight - height,
                          width: width, height: height),
            isDetached: false)
    }

    // 글이 차지할 높이를 재서 창 높이를 정한다 (스프라이트 48 + 여백 28이 최소)
    static func height(for text: String) -> CGFloat {
        let textWidth = width - ToastView.horizontalPadding * 2 - ToastView.spriteSize
            - ToastView.spacing
        let bounds = (text as NSString).boundingRect(
            with: NSSize(width: textWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: textFont])
        let needed = ceil(bounds.height) + ToastView.verticalPadding * 2 + 6
        return min(maximumHeight, max(minimumHeight, needed))
    }

    private func scheduleDismiss(after seconds: Double) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    private func hideWindow() {
        panel?.orderOut(nil)
        panel = nil
    }

    private func clear() {
        dismissTask?.cancel()
        dismissTask = nil
        current = nil
        hideWindow()
    }
}
