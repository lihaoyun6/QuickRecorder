//
//  WinSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/17.
//

import SwiftUI
import Foundation
import AVFoundation
import ScreenCaptureKit

struct WinSelector: View {
    private enum Phase {
        case loading, ready, needsPermission, failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var displays = [SCDisplay]()
    @State private var windows = [SCWindow]()
    @State private var thumbnails = [CGWindowID: NSImage]()
    @State private var refreshID = 0
    @State private var selected = [SCWindow]()
    @State private var displayID: CGDirectDisplayID?
    @State private var showFilters = false
    @State private var showUntitled = true
    @State private var donotCapture = false
    @State private var autoStop = 0
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        RecordingSelectorPanel(title: "Select Windows", autoStop: $autoStop, canStart: !selected.isEmpty,
                               selectionCount: selected.count, refresh: { refreshID += 1 }, start: startRecording,
                               tools: { windowTools }) {
            switch phase {
            case .loading:
                ProgressView("Loading windows…").controlSize(.small)
            case .needsPermission:
                VStack(spacing: 12) {
                    statusMessage("Screen recording access required", icon: "lock", detail: Text("Allow QuickRecorder to read windows in System Settings, then refresh."))
                    Button("Open Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                    }
                }
            case .failed(let reason):
                statusMessage("Couldn't load windows", icon: "exclamationmark.circle", detail: Text(verbatim: reason))
            case .ready:
                windowList
            }
        }
        .task(id: refreshID) { await loadWindows() }
    }

    private var display: SCDisplay? { displays.first { $0.displayID == displayID } }

    private var windowList: some View {
        VStack(alignment: .leading, spacing: 8) {
            if displays.count > 1 {
                Picker("Screen", selection: $displayID) {
                    ForEach(displays, id: \.displayID) { screen in
                        Text(displayName(screen)).tag(Optional(screen.displayID))
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()
                .onChange(of: displayID) { _ in selected.removeAll() }
            } else if let display {
                Label(displayName(display), systemImage: "display")
                    .font(.callout).foregroundStyle(.secondary)
            }
            let targets = windows.filter { window in
                guard let display else { return false }
                return display.frame.intersects(window.frame) && (showUntitled || !(window.title ?? "").isEmpty)
            }
            if targets.isEmpty {
                statusMessage("No windows to select", icon: "macwindow",
                              detail: Text("Open a window on this display, then refresh."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        ForEach(targets, id: \.windowID) { window in windowButton(window) }
                    }
                    .padding(2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func displayName(_ screen: SCDisplay) -> String {
        screen.nsScreen?.localizedName ?? ("Display ".local + String(screen.displayID))
    }

    private func statusMessage(_ title: LocalizedStringKey, icon: String, detail: Text) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.title).foregroundStyle(.secondary)
            Text(title).font(.headline)
            detail.font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: 360)
    }

    @ViewBuilder private var windowTools: some View {
        Button { WindowHighlighter.shared.registerMouseMonitor() } label: {
            Image("window.select").resizable().scaledToFit().frame(width: 16, height: 16)
        }
        .help("Select Window Directly")
        .accessibilityLabel(Text("Select Window Directly"))
        Button { showFilters = true } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
        }
        .help("Window Filters")
        .accessibilityLabel(Text("Window Filters"))
        .popover(isPresented: $showFilters) {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Show Windows with No Title", isOn: $showUntitled)
                Toggle("Don't Create Thumbnails", isOn: $donotCapture)
            }
            .toggleStyle(.checkbox)
            .onChange(of: showUntitled) { show in
                if !show { selected.removeAll { ($0.title ?? "").isEmpty } }
            }
            .onChange(of: donotCapture) { _ in refreshID += 1 }
            .padding(12)
        }
    }

    private func windowButton(_ window: SCWindow) -> some View {
        let app = window.owningApplication
        let appName = app.flatMap { $0.applicationName.isEmpty ? $0.bundleIdentifier : $0.applicationName } ?? ""
        let title = window.title.flatMap { $0.isEmpty ? nil : $0 } ?? appName
        let appIcon = app.flatMap(SCContext.getAppIcon)
        return Button {
            if let index = selected.firstIndex(where: { $0.windowID == window.windowID }) {
                selected.remove(at: index)
            } else {
                selected.append(window)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .overlay {
                        if let image = thumbnails[window.windowID] {
                            Image(nsImage: image).resizable().scaledToFit().padding(4)
                        } else if let appIcon {
                            Image(nsImage: appIcon).resizable().scaledToFit().frame(width: 36, height: 36)
                        } else {
                            Image(systemName: "macwindow").font(.title).foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title).font(.body.weight(.medium)).lineLimit(1)
                if !appName.isEmpty && title != appName {
                    Text(appName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .buttonStyle(RecordingTargetStyle(isSelected: selected.contains { $0.windowID == window.windowID }))
        .help(title)
    }

    @MainActor
    private func loadWindows() async {
        phase = .loading
        selected.removeAll()
        thumbnails = [:]
        let content: SCShareableContent
        do {
            content = try await SCContext.fetchAvailableContent(onScreenWindowsOnly: true)
        } catch {
            guard !Task.isCancelled else { return }
            if let streamError = error as? SCStreamError, streamError.code == .userDeclined {
                phase = .needsPermission
            } else {
                phase = .failed(error.localizedDescription)
            }
            return
        }
        let activeDisplayID = displayID ?? NSApp.windows.first { $0.title == "Window Selector".local }?.screen?.displayID
        displays = content.displays.sorted { $0.displayID < $1.displayID }
        displayID = displays.first { $0.displayID == activeDisplayID }?.displayID ?? displays.first?.displayID
        windows = SCContext.getWindows(in: content).filter { window in
            guard let app = window.owningApplication, app.processID != ProcessInfo.processInfo.processIdentifier else { return false }
            if !(window.title ?? "").isEmpty { return true }
            // Untitled document windows are capturable. Desktop and overlay surfaces are not document choices.
            return window.windowLayer == 0 && app.bundleIdentifier != "com.apple.finder"
        }
        if windows.isEmpty && !CGPreflightScreenCaptureAccess() {
            phase = .needsPermission
            return
        }
        phase = .ready
        guard !donotCapture else { return }
        for window in windows {
            let windowID = window.windowID
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let image = await captureThumbnail(filter: filter, size: window.frame.size, fitting: CGSize(width: 320, height: 180)) {
                CGWindowListCreateImage(.null, .optionIncludingWindow, windowID, [.boundsIgnoreFraming, .nominalResolution])
                    .map { NSImage(cgImage: $0, size: .zero) }
            }
            guard !Task.isCancelled else { return }
            thumbnails[window.windowID] = image
        }
    }

    func startRecording() {
        guard let display, !selected.isEmpty else { return }
        let windows = selected
        closeAllWindow()
        appDelegate.createCountdownPanel(screen: display) {
            SCContext.autoStop = autoStop
            appDelegate.prepRecord(type: windows.count == 1 ? "window" : "windows", screens: display, windows: windows, applications: nil)
        }
    }
}
