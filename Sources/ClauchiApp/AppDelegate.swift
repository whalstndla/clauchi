import AppKit
import SwiftUI
import ClauchiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var model: AppModel!
    private var pillPanel: NotchPanel!
    private var expandedPanel: NotchPanel?
    private var outsideClickMonitor: Any?
    private var escapeKeyMonitor: Any?

    static let expandedPanelSize = CGSize(width: 340, height: 440)
    static let panelAnimationSeconds = 0.16
    static let panelSlideDistance: CGFloat = 10
    static let escapeKeyCode: UInt16 = 53

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = AppModel()
        setupPillPanel()
        NotificationCenter.default.addObserver(
            forName: .clauchiHoverChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updatePillFrame() }
        }
        NotificationCenter.default.addObserver(
            forName: .clauchiPanelToggled, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.syncExpandedPanel() }
        }
        // 화면 구성이 바뀌면(외장 모니터 연결·해상도 변경) 알약 위치를 다시 잡는다
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updatePillFrame() }
        }
        HookInstaller.offerInstallIfNeeded()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.saveNow()
    }

    private func setupPillPanel() {
        let metrics = Self.pillMetrics(hovering: false)
        pillPanel = NotchPanel(contentRect: metrics.frame)
        pillPanel.setContent(PillView(model: model))
        pillPanel.orderFrontRegardless()
    }

    private func updatePillFrame() {
        let metrics = Self.pillMetrics(hovering: model.isHovering)
        pillPanel.setFrame(metrics.frame, display: true, animate: true)
    }

    private func syncExpandedPanel() {
        if model.isPanelOpen { openExpandedPanel() } else { closeExpandedPanel() }
        model.toastPresenter.setPanelOpen(model.isPanelOpen)
    }

    private func expandedPanelFrame() -> NSRect {
        let screen = Self.targetScreen()
        let barHeight = screen.safeAreaInsets.top > 0 ? screen.safeAreaInsets.top : 32
        let size = Self.expandedPanelSize
        return NSRect(x: screen.frame.midX - size.width / 2,
                      y: screen.frame.maxY - barHeight - size.height,
                      width: size.width, height: size.height)
    }

    // 노치에서 살짝 내려오며 나타난다. 패널은 한 번 만들어 재사용한다(열 때마다 새로 만들지 않음)
    private func openExpandedPanel() {
        let finalFrame = expandedPanelFrame()
        let panel = expandedPanel ?? makeExpandedPanel(frame: finalFrame)
        expandedPanel = panel
        panel.setFrame(finalFrame.offsetBy(dx: 0, dy: Self.panelSlideDistance), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.panelAnimationSeconds
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(finalFrame, display: true)
        }
        installDismissMonitors()
    }

    private func makeExpandedPanel(frame: NSRect) -> NotchPanel {
        let panel = NotchPanel(contentRect: frame)
        // 확장 패널은 TextField(이름 변경·말걸기)가 있어 키 입력을 허용한다
        panel.allowsKeyboardInput = true
        panel.hasShadow = true
        panel.setContent(ExpandedPanelView(model: model))
        return panel
    }

    private func closeExpandedPanel() {
        removeDismissMonitors()
        guard let panel = expandedPanel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = Self.panelAnimationSeconds
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                // 닫히는 애니메이션 도중 다시 열렸으면 숨기지 않는다
                if self?.model.isPanelOpen == false { panel.orderOut(nil) }
            }
        })
    }

    // 패널 바깥을 누르거나 Esc를 누르면 닫는다.
    // - 바깥 클릭: 다른 앱으로 가는 클릭만 잡는 전역 모니터 (우리 패널 안 클릭은 오지 않는다)
    // - Esc: 패널이 키 입력을 받는 동안(입력창을 누른 뒤)만 동작한다. 패널을 열 때 키 포커스를
    //   가져오지 않는 것은 의도 — 열어 둔 채 다른 앱에서 계속 타이핑할 수 있어야 한다.
    private func installDismissMonitors() {
        removeDismissMonitors()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.model.isPanelOpen = false }
        }
        escapeKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == Self.escapeKeyCode else { return event }
            Task { @MainActor in self?.model.isPanelOpen = false }
            return nil
        }
    }

    private func removeDismissMonitors() {
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        if let escapeKeyMonitor { NSEvent.removeMonitor(escapeKeyMonitor) }
        outsideClickMonitor = nil
        escapeKeyMonitor = nil
    }

    // 내장 노치 디스플레이 우선, 없으면 메인 화면 (스펙 §7)
    static func targetScreen() -> NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 }
            ?? NSScreen.main ?? NSScreen.screens[0]
    }

    static func pillMetrics(hovering: Bool) -> NotchLayout.PillMetrics {
        let screen = targetScreen()
        let safeTop = screen.safeAreaInsets.top
        var notchWidth: CGFloat = 0
        if safeTop > 0 {
            let leftArea = screen.auxiliaryTopLeftArea
            let rightArea = screen.auxiliaryTopRightArea
            if let leftArea, let rightArea {
                notchWidth = screen.frame.width - leftArea.width - rightArea.width
            }
        }
        return NotchLayout.pillMetrics(
            screenFrame: screen.frame, notchWidth: notchWidth,
            barHeight: safeTop > 0 ? safeTop : 32, wingWidth: 56,
            hoverExpansion: hovering ? 44 : 0)
    }
}
