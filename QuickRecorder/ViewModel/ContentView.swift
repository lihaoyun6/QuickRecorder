//
//  ContentView.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI
import ScreenCaptureKit

struct ContentView: View {
    var fromStatusBar = false
    @AppStorage("showOnDock") private var showOnDock = true
    @AppStorage("showMenubar") private var showMenubar = false
    @State private var showsDevices = false

    private var columns: Int {
        if fromStatusBar { return 3 }
        if #available(macOS 13, *) { return 6 }
        return 5
    }

    var body: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(112), spacing: 8), count: columns), spacing: 8) {
                modeButton("Screen", symbol: "display") {
                    closeMainWindow()
                    AppDelegate.shared.createNewWindow(view: ScreenSelector(), title: "Screen Selector".local)
                }
                modeButton("Screen Area", symbol: "viewfinder", action: chooseArea)
                modeButton("Application", symbol: "square.grid.2x2") {
                    closeMainWindow()
                    AppDelegate.shared.createNewWindow(view: AppSelector(), title: "App Selector".local)
                }
                modeButton("Window", symbol: "macwindow") {
                    closeMainWindow()
                    AppDelegate.shared.createNewWindow(view: WinSelector(), title: "Window Selector".local)
                }
                if #available(macOS 13, *) {
                    modeButton("System Audio", symbol: "waveform", action: recordAudio)
                }
                modeButton("Mobile Device", symbol: "apps.ipad") {
                    showsDevices = true
                }
                .popover(isPresented: $showsDevices, arrowEdge: .bottom) {
                    iDevicePopoverView(closePopover: { showsDevices = false })
                }
            }

            Divider()

            HStack(spacing: 8) {
                if #available(macOS 13, *) {
                    LauncherMicrophone(fromStatusBar: fromStatusBar)
                }
                Spacer(minLength: 8)
                PreferencesButton()
                if fromStatusBar || (!showOnDock && !showMenubar) {
                    Button("Quit") { NSApp.terminate(nil) }
                }
                if !fromStatusBar {
                    Button(action: closeMainWindow) {
                        Label("Close", systemImage: "xmark").labelStyle(.iconOnly)
                    }
                    .help("Close")
                }
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
            .buttonBorderShape(.recordingControl)
        }
        .frame(width: CGFloat(columns) * 112 + CGFloat(columns - 1) * 8)
        .padding(16)
        .background { seasonalBackground.allowsHitTesting(false) }
        .background {
            if !fromStatusBar {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.regularMaterial)
                    .environment(\.controlActiveState, .active)
            }
        }
    }

    @ViewBuilder private var seasonalBackground: some View {
        if isTodayChristmas() && isAllowChristmas() {
            seasonalParticles(["snowflake1", "snowflake2", "snowflake3", "christmasTree1", "christmasTree2"])
        } else if isChineseNewYear() && isAllowChineseNewYear() {
            let images = ["fuzi1", "fuzi2", "fuzi3", "hongbao1", "hongbao3"]
            seasonalParticles(fromStatusBar ? images + ["hongbao2"] : images)
        }
    }

    private func seasonalParticles(_ images: [String]) -> some View {
        GeometryReader { size in
            SurpriseView(snowflakes: images, width: size.size.width, height: size.size.height,
                         velocity: fromStatusBar ? 16 : 12, lifetime: fromStatusBar ? 30 : 24,
                         alphaSpeed: fromStatusBar ? -0.05 : -0.07)
        }
        .opacity(0.5)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func modeButton(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(Color.mypurple)
                    .frame(height: 25)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(RecordingModeButtonStyle())
    }

    private func chooseArea() {
        closeMainWindow()
        SCContext.updateAvailableContent {
            DispatchQueue.main.async {
                let size = NSSize(width: 600, height: 450)
                AppDelegate.shared.showAreaSelector(size: size)
                var currentDisplay = SCContext.getSCDisplayWithMouse()
                mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .rightMouseDown, .leftMouseDown, .otherMouseDown]) { _ in
                    let display = SCContext.getSCDisplayWithMouse()
                    if display != currentDisplay {
                        currentDisplay = display
                        closeAllWindow()
                        AppDelegate.shared.showAreaSelector(size: size)
                    }
                }
            }
        }
    }

    private func recordAudio() {
        guard let display = SCContext.getSCDisplayWithMouse() else { return }
        closeMainWindow()
        AppDelegate.shared.createCountdownPanel(screen: display) {
            AppDelegate.shared.prepRecord(type: "audio", screens: SCContext.getSCDisplayWithMouse(), windows: nil, applications: nil)
        }
    }
}

struct CountdownView: View {
    @State var countdownValue: Int = 00
    @State private var timer: Timer?
    var atEnd: () -> Void

    var body: some View {
        ZStack {
            Color.mypurple.environment(\.colorScheme, .dark)
            Text("\(countdownValue)")
                .font(.system(size: 72))
                .foregroundColor(.white)
                .offset(y: -10)
            Button(action: {
                timer?.invalidate()
                for w in NSApp.windows.filter({
                    $0.title == "Countdown Panel".local ||
                    $0.title == "Area Overlayer".local
                }) { w.close() }
            }, label: {
                ZStack {
                    Color.white.opacity(0.2)
                    Text("Cancel").foregroundColor(.white)
                }.frame(width: 120, height: 24)
            })
            .buttonStyle(.plain)
            .padding(.top, 96)
        }
        .frame(width: 120, height: 120)
        .cornerRadius(10)
        .onAppear{
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
                if countdownValue > 1 {
                    countdownValue -= 1
                } else {
                    timer.invalidate()
                    if let w = NSApp.windows.first(where: { $0.title == "Countdown Panel".local }) { w.close() }
                    atEnd()
                }
            }
        }
    }
}


extension AppDelegate {
    func showAreaSelector(size: NSSize, noPanel: Bool = false) {
        guard let scDisplay = SCContext.getSCDisplayWithMouse() else { return }
        guard let screen = scDisplay.nsScreen else { return }
        let screenshotWindow = ScreenshotWindow(contentRect: screen.frame, backing: .buffered, defer: false, size: size, force: noPanel)
        screenshotWindow.title = "Area Selector".local
        //screenshotWindow.orderFront(self)
        screenshotWindow.orderFrontRegardless()
        if !noPanel {
            let contentView = NSHostingView(rootView: AreaSelector(screen: scDisplay))
            let size = contentView.fittingSize
            let wX = screen.visibleFrame.midX - size.width / 2
            let wY = screen.visibleFrame.minY + 80
            contentView.focusRingType = .none
            let frame = NSRect(origin: NSPoint(x: wX, y: wY), size: size)
            let areaPanel = NSPanel(contentRect: frame, styleMask: [.fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
            areaPanel.collectionBehavior = [.canJoinAllSpaces]
            areaPanel.level = .screenSaver
            areaPanel.title = "Start Recording".local
            areaPanel.contentView = contentView
            areaPanel.isOpaque = false
            areaPanel.backgroundColor = .clear
            areaPanel.titleVisibility = .hidden
            areaPanel.isReleasedWhenClosed = false
            areaPanel.titlebarAppearsTransparent = true
            areaPanel.isMovableByWindowBackground = true
            areaPanel.orderFront(self)
        }
    }
    
    func createCountdownPanel(screen: SCDisplay, action: @escaping () -> Void) {
        guard let screen = screen.nsScreen else { return }
        let countdown = ud.integer(forKey: "countdown")
        if countdown == 0 {
            action()
        } else {
            let wX = (screen.frame.width - 120) / 2 + screen.frame.minX
            let wY = (screen.frame.height - 120) / 2 + screen.frame.minY
            let frame =  NSRect(x: wX, y: wY, width: 120, height: 120)
            let contentView = NSHostingView(rootView: CountdownView(countdownValue: countdown, atEnd: action))
            contentView.frame = frame
            countdownPanel.contentView = contentView
            countdownPanel.setFrame(frame, display: true)
            countdownPanel.makeKeyAndOrderFront(self)
        }
    }
    
    func createNewWindow(view: some View, title: String, random: Bool = false, only: Bool = true) {
        guard let screen = SCContext.getScreenWithMouse() else { return }
        if only { closeAllWindow() }
        var seed = 0.0
        if random { seed = CGFloat(Int(arc4random_uniform(401)) - 200) }
        let wX = (screen.frame.width - 780) / 2 + seed + screen.frame.minX
        let wY = (screen.frame.height - 555) / 2 + 100 + seed + screen.frame.minY
        let contentView = NSHostingView(rootView: view)
        contentView.frame = NSRect(x: wX, y: wY, width: 780, height: 555)
        let window = NSWindow(contentRect: contentView.frame, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = title
        window.contentView = contentView
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(self)
        window.orderFrontRegardless()
    }
}

extension View {
    func needScale() -> some View {
        if #available(macOS 14, *) {
            return self.scaleEffect(0.8).padding(.leading, -4)
        } else {
            return self
        }
    }
}


/*#Preview {
    ContentView()
}
*/
