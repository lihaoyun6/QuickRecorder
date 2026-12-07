//
//  AppSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//

import SwiftUI
import Combine
import ScreenCaptureKit

struct AppSelector: View {
    @StateObject var viewModel = AppSelectorViewModel()
    @State private var selected = [SCRunningApplication]()
    @State private var display: SCDisplay?
    @State private var refreshID = 0
    @State private var autoStop = 0
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        RecordingSelectorPanel(title: "Select Applications", autoStop: $autoStop,
                               canStart: !selected.isEmpty, selectionCount: selected.count, refresh: { refreshID += 1 }, start: startRecording) {
            TabView(selection: $display) {
                let allApps = viewModel.allApps.sorted(by: { $0.key.displayID < $1.key.displayID })
                ForEach(allApps, id: \.key) { screen, apps in
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                            ForEach(apps, id: \.processID) { app in
                                appButton(app)
                            }
                        }
                        .padding(8)
                    }
                    .tag(Optional(screen))
                    .tabItem { Text(screen.nsScreen?.localizedName ?? ("Display ".local + "\(screen.displayID)")) }
                }
            }
            .onChange(of: display) { _ in selected.removeAll() }
        }
        .task(id: refreshID) {
            selected.removeAll()
            display = nil
            await viewModel.updateAppList()
            guard !Task.isCancelled else { return }
            let screens = viewModel.allApps.keys.sorted { $0.displayID < $1.displayID }
            let screenID = NSApp.windows.first { $0.title == "App Selector".local }?.screen?.displayID
            display = screens.first { $0.displayID == screenID } ?? screens.first
        }
    }

    private func appButton(_ app: SCRunningApplication) -> some View {
        let name = app.applicationName.isEmpty ? app.bundleIdentifier : app.applicationName
        return Button {
            if selected.contains(app) {
                selected.removeAll { $0 == app }
            } else {
                selected.append(app)
            }
        } label: {
            VStack(spacing: 8) {
                if let icon = SCContext.getAppIcon(app) {
                    Image(nsImage: icon).resizable().frame(width: 56, height: 56)
                }
                Text(name).lineLimit(1)
            }
        }
        .buttonStyle(RecordingTargetStyle(isSelected: selected.contains(app)))
        .help(name)
    }

    func startRecording() {
        guard let display, !selected.isEmpty else { return }
        let apps = selected
        closeAllWindow()
        appDelegate.createCountdownPanel(screen: display) {
            SCContext.autoStop = autoStop
            appDelegate.prepRecord(type: "application", screens: display, windows: nil, applications: apps)
        }
    }
}

class AppSelectorViewModel: ObservableObject {
    @Published var allApps = [SCDisplay: [SCRunningApplication]]()

    @MainActor
    func updateAppList() async {
        allApps = [:]
        guard let content = await SCContext.updateAvailableContent(onScreenWindowsOnly: true), !Task.isCancelled else { return }
        let windows = SCContext.getWindows(in: content)
        allApps = Dictionary(uniqueKeysWithValues: content.displays.map { screen in
            var apps = [SCRunningApplication]()
            for window in windows where NSIntersectsRect(screen.frame, window.frame) {
                if let app = window.owningApplication, !apps.contains(app) { apps.append(app) }
            }
            return (screen, apps)
        })
    }
}

extension ButtonBorderShape {
    static var recordingControl: Self {
        if #available(macOS 14, *) { return .capsule }
        return .roundedRectangle
    }
}

struct RecordingSelectorPanel<Content: View, Tools: View>: View {
    let title: LocalizedStringKey
    @Binding var autoStop: Int
    let canStart: Bool
    let selectionCount: Int?
    let refresh: () -> Void
    let start: () -> Void
    let tools: Tools
    let content: Content

    init(title: LocalizedStringKey, autoStop: Binding<Int>, canStart: Bool, selectionCount: Int? = nil, refresh: @escaping () -> Void,
         start: @escaping () -> Void, @ViewBuilder tools: () -> Tools = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        _autoStop = autoStop
        self.canStart = canStart
        self.selectionCount = selectionCount
        self.refresh = refresh
        self.start = start
        self.tools = tools()
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(title).font(.title2.weight(.semibold))
                Spacer()
                tools
                Button(action: refresh) {
                    Label("Refresh", systemImage: "arrow.clockwise").labelStyle(.iconOnly)
                }
                .help("Refresh")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.recordingControl)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

            Divider()
            HStack(spacing: 12) {
                RecordingOptionsButton()
                if let selectionCount, selectionCount > 0 {
                    Text("\(selectionCount) selected")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                RecordingStartControls(autoStop: $autoStop, canStart: canStart, start: start)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 780, height: 555)
    }
}

struct RecordingOptionsButton: View {
    @State private var showsOptions = false

    var body: some View {
        Button { showsOptions.toggle() } label: {
            Label("Recording Options", systemImage: "slider.horizontal.3")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.recordingControl)
        .popover(isPresented: $showsOptions, arrowEdge: .top) {
            OptionsView()
                .fixedSize()
                .padding(16)
        }
    }
}

struct RecordingTargetStyle: ButtonStyle {
    let isSelected: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let tint: Color = isSelected ? .mypurple : .primary
        configuration.label
            .font(.callout)
            .foregroundStyle(.primary)
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(shape.fill(tint.opacity(configuration.isPressed ? 0.18 : isSelected || isHovered ? 0.10 : 0.035)))
            .overlay(shape.strokeBorder(isSelected ? Color.mypurple : .clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.mypurple)
                        .font(.system(size: 18, weight: .semibold))
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct RecordingStartControls: View {
    @Binding var autoStop: Int
    var canStart = true
    let start: () -> Void
    @State private var showsTimer = false

    var body: some View {
        HStack(spacing: 8) {
            Button { showsTimer.toggle() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                    if autoStop > 0 {
                        Text("\(autoStop) min").monospacedDigit()
                    }
                }
                .foregroundStyle(autoStop > 0 ? Color.mypurple : .primary)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("Stop Timer"))
            .help("Stop Timer")
            .popover(isPresented: $showsTimer) {
                HStack(spacing: 8) {
                    Text(" Stop after")
                    TextField("", value: $autoStop, formatter: NumberFormatter())
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 48)
                    Stepper("", value: $autoStop).labelsHidden()
                    Text("minutes ")
                }
                .fixedSize()
                .padding(12)
            }
            Button(action: start) {
                Label("Start", systemImage: "record.circle")
                    .font(.body.weight(.semibold))
            }
            .buttonStyle(RecordingStartStyle())
            .disabled(!canStart)
        }
        .buttonBorderShape(.recordingControl)
        .fixedSize()
    }
}

private struct RecordingStartStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .frame(height: 28)
            .foregroundStyle(isEnabled ? Color.white : .secondary)
            .background {
                Capsule().fill(isEnabled ? Color.mypurple : Color.primary.opacity(0.08))
                    .overlay {
                        if isEnabled {
                            Capsule().fill(.black.opacity(configuration.isPressed ? 0.18 : isHovered ? 0.08 : 0))
                        }
                    }
            }
            .overlay {
                if isFocused {
                    Capsule().inset(by: -2).stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                }
            }
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
    }
}

struct OptionsView: View {
    @State private var micList = SCContext.getMicrophone()
    
    @AppStorage("frameRate")      private var frameRate: Int = 60
    @AppStorage("videoQuality")   private var videoQuality: Double = 1.0
    @AppStorage("showMouse")      private var showMouse: Bool = true
    @AppStorage("recordMic")      private var recordMic: Bool = false
    @AppStorage("recordWinSound") private var recordWinSound: Bool = true
    @AppStorage("background")     private var background: BackgroundType = .wallpaper
    @AppStorage("highRes")        private var highRes: Int = 2
    @AppStorage("recordHDR")      private var recordHDR: Bool = false
    @AppStorage("micDevice")      private var micDevice: String = "default"
    @AppStorage("enableAEC")      private var enableAEC: Bool = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Video").font(.headline)
            VStack(spacing: 8) {
                option("Resolution", selection: $highRes) {
                    Text("High (auto)").tag(2)
                    Text("Normal (1x)").tag(1)
                }
                option("Frame Rate", selection: $frameRate) {
                    let rates = [240, 144, 120, 90, 60, 30, 24, 15, 10]
                    if !rates.contains(frameRate) { Text("\(frameRate) FPS").tag(frameRate) }
                    ForEach(rates, id: \.self) { rate in Text("\(rate) FPS").tag(rate) }
                }
                option("Quality", selection: $videoQuality) {
                    Text("High").tag(1.0)
                    Text("Medium").tag(0.7)
                    Text("Low").tag(0.3)
                }
                option("Background", selection: $background) {
                    Text("Wallpaper").tag(BackgroundType.wallpaper)
                    if ud.bool(forKey: "withAlpha") { Text("Transparent").tag(BackgroundType.clear) }
                    Text("Black").tag(BackgroundType.black)
                    Text("White").tag(BackgroundType.white)
                    Text("Gray").tag(BackgroundType.gray)
                    Text("Yellow").tag(BackgroundType.yellow)
                    Text("Orange").tag(BackgroundType.orange)
                    Text("Green").tag(BackgroundType.green)
                    Text("Blue").tag(BackgroundType.blue)
                    Text("Red").tag(BackgroundType.red)
                    Text("Custom").tag(BackgroundType.custom)
                }
            }
            HStack(spacing: 16) {
                Toggle("Record Cursor", isOn: $showMouse)
                if #available(macOS 15, *) { Toggle("Record HDR", isOn: $recordHDR) }
            }
            Divider()
            Text("Audio").font(.headline)
            if #available(macOS 13, *) { Toggle("App's Audio", isOn: $recordWinSound) }
            HStack(spacing: 8) {
                Toggle("Microphone", isOn: $recordMic)
                    .disabled(micList.isEmpty)
                    .onChange(of: recordMic) { _ in Task { await SCContext.performMicCheck() } }
                Spacer(minLength: 0)
                if micDevice != "default" && enableAEC {
                    Button(action: showMicrophoneCompatibilityWarning) {
                        Label("Compatibility Warning", systemImage: "exclamationmark.triangle").labelStyle(.iconOnly)
                    }
                    .help("Compatibility Warning")
                }
                Picker("Microphone", selection: $micDevice) {
                    Text("Default").tag("default")
                    ForEach(micList, id: \.uniqueID) { device in
                        Text(device.localizedName).tag(device.localizedName)
                    }
                }
                .labelsHidden()
                .frame(width: 150, alignment: .leading)
                .disabled(!recordMic)
            }
            .onAppear {
                if micList.isEmpty { recordMic = false }
                if !micList.contains(where: { $0.localizedName == micDevice }) { micDevice = "default" }
            }
        }
        .toggleStyle(.checkbox)
        .tint(.mypurple)
        .frame(width: 304)
    }

    private func option<Value: Hashable, Choices: View>(_ title: LocalizedStringKey, selection: Binding<Value>,
                                                        @ViewBuilder choices: () -> Choices) -> some View {
        HStack {
            Text(title).accessibilityHidden(true)
            Spacer()
            Picker(title, selection: selection, content: choices)
                .labelsHidden()
                .frame(width: 150, alignment: .leading)
        }
    }
}
