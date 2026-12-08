//
//  StatusBarItem.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI

class PopoverState: ObservableObject {
    static let shared = PopoverState()
    @Published var isShowing: Bool = false
    @Published var isPaused: Bool = false
}

struct StatusBarItem: View {
    @State private var deviceWindowIsShowing = deviceWindow.isVisible
    @State private var isHovering = false
    @State private var recordingLength = "00:00"
    @ObservedObject private var popoverState = PopoverState.shared
    @AppStorage("miniStatusBar") private var miniStatusBar = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    var body: some View {
        HStack(spacing: 0) {
            if let type = SCContext.streamType {
                recordingControls(for: type)
                    .onChange(of: miniStatusBar) { _ in
                        let width = getStatusBarWidth()
                        statusBarItem.length = width
                        if controlPanel.isVisible {
                            let frame = controlPanel.frame
                            controlPanel.setFrame(frame.insetBy(dx: (frame.width - width) / 2, dy: 0), display: true)
                        }
                    }
                    .popover(isPresented: $popoverState.isShowing, arrowEdge: .bottom) {
                        CameraPopoverView(closePopover: { popoverState.isShowing = false })
                    }
                    .onReceive(updateTimer) { t in
                        recordingLength = SCContext.getRecordingLength()
                        let timePassed = Date.now.timeIntervalSince(SCContext.startTime ?? t)
                        if SCContext.autoStop != 0 && timePassed / 60 >= CGFloat(SCContext.autoStop) { SCContext.stopRecording() }
                        if let window = statusBarItem.button?.window,
                           window.occlusionState.contains(.visible),
                           window.screen?.frame.contains(window.frame) == true {
                            if controlPanel.isVisible { controlPanel.close() }
                            return
                        }
                        guard SCContext.streamType != nil, !controlPanel.isVisible,
                              let screen = SCContext.getScreenWithMouse() else { return }
                        let available = screen.visibleFrame
                        let width = getStatusBarWidth()
                        let height: CGFloat = 24
                        let frame = NSRect(x: available.midX - width / 2, y: available.maxY - height,
                                           width: width, height: height)
                        controlPanel.contentView = NSHostingView(rootView: StatusBarItem())
                        controlPanel.setFrame(frame, display: true)
                        controlPanel.makeKeyAndOrderFront(nil)
                    }
            } else if ud.bool(forKey: "showMenubar") {
                Button(action: {
                    popoverState.isShowing = true
                }, label: {
                    ZStack {
                        Color.white.opacity(0.0001)
                        Image(systemName: "dot.circle.and.hand.point.up.left.fill")
                            .font(.system(size: 14, weight: .medium))
                            .offset(y: 1)
                    }
                })
                .buttonStyle(.plain)
                .popover(isPresented: $popoverState.isShowing, arrowEdge: .bottom) {
                    ContentView(fromStatusBar: true)
                        .onAppear {
                            closeAllWindow()
                            if isMacOS12 { NSApp.activate(ignoringOtherApps: true) }
                        }
                }
            }
        }
        .onTapGesture {}
        .onHover { hovering in
            isHovering = hovering
            hideMousePointer = hovering
            hideScreenMagnifier = hovering
        }
    }

    private func recordingControls(for type: StreamType) -> some View {
        let showsActions = !miniStatusBar || isHovering || voiceOverEnabled
        return HStack(spacing: 0) {
            if showsActions {
                control("stop.fill", label: "Stop Recording", action: SCContext.stopRecording)
                if type != .idevice {
                    control(popoverState.isPaused ? "play.fill" : "pause.fill",
                            label: popoverState.isPaused ? "Resume Recording" : "Pause Recording",
                            action: SCContext.pauseRecording)
                }
            }
            if !miniStatusBar || !showsActions {
                HStack(spacing: 4) {
                    if miniStatusBar {
                        Image(systemName: popoverState.isPaused ? "pause.fill" : "circle.fill")
                            .font(.system(size: 7, weight: .bold))
                    }
                    Text(verbatim: recordingLength)
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
            }
            if showsActions && type != .systemaudio && (!miniStatusBar || type != .window) {
                if !miniStatusBar {
                    Rectangle().fill(.white.opacity(0.32)).frame(width: 1, height: 10)
                        .padding(.horizontal, 3)
                }
                if type == .idevice {
                    control(deviceWindowIsShowing ? "eye.fill" : "eye.slash",
                            label: deviceWindowIsShowing ? "Hide Device Preview" : "Show Device Preview") {
                        if deviceWindow.isVisible { deviceWindow.close() } else { deviceWindow.orderFront(nil) }
                        deviceWindowIsShowing = deviceWindow.isVisible
                    }
                } else {
                    control(SCContext.isCameraRunning() ? "video.fill" : "video", label: "Camera Overlay") {
                        popoverState.isShowing = true
                    }
                }
            }
        }
        .padding(.horizontal, 3)
        .frame(maxWidth: .infinity)
        .frame(height: 20)
        .foregroundStyle(.white)
        .background(Capsule().fill(Color.mypurple))
        .padding(.horizontal, 3)
        .contentShape(Rectangle())
    }

    private func control(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordingControlStyle())
        .accessibilityLabel(Text(label))
        .help(Text(label))
    }
}

private struct RecordingControlStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                Circle()
                    .fill(.white.opacity(configuration.isPressed ? 0.32 : isHovered ? 0.18 : 0))
                    .frame(width: 18, height: 18)
            }
            .onHover { isHovered = $0 }
    }
}

func installStatusBarMouseMonitor(for item: NSStatusItem) -> Any? {
    guard #available(macOS 27, *) else { return nil }
    return NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { event in
        guard let window = event.window, window === item.button?.window else { return event }

        // macOS 27 can report the center of the entire item for clicks on any of its buttons.
        let reported = event.locationInWindow
        guard abs(reported.x - window.frame.width / 2) <= 0.5,
              abs(reported.y - window.frame.height / 2) <= 0.5 else { return event }
        let location = window.mouseLocationOutsideOfEventStream
        guard location != reported else { return event }
        return NSEvent.mouseEvent(with: event.type, location: location, modifierFlags: event.modifierFlags,
                                  timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
                                  eventNumber: event.eventNumber, clickCount: event.clickCount,
                                  pressure: event.pressure) ?? event
    }
}

func updateStatusBar() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
        if SCContext.streamType == nil && !ud.bool(forKey: "showMenubar") {
            statusBarItem.isVisible = false
            return
        }
        guard let button = statusBarItem.button else { return }
        statusBarItem.length = getStatusBarWidth()
        let iconView = NSHostingView(rootView: StatusBarItem())
        iconView.frame = button.bounds
        iconView.autoresizingMask = [.width, .height]
        button.subviews = [iconView]
        button.setAccessibilityLabel("QuickRecorder")
        statusBarItem.isVisible = true
    }
}
