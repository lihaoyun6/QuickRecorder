//
//  ScreenSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/18.
//

import SwiftUI
import ScreenCaptureKit

struct ScreenSelector: View {
    @State private var screens = [SCDisplay]()
    @State private var thumbnails = [CGDirectDisplayID: NSImage]()
    @State private var refreshID = 0
    
    @State private var selected: SCDisplay?
    @State private var autoStop = 0
    var appDelegate = AppDelegate.shared
    
    var body: some View {
        RecordingSelectorPanel(title: "Select a Display", autoStop: $autoStop,
                               canStart: selected != nil, refresh: { refreshID += 1 }, start: startRecording) {
            let single = screens.count == 1
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: single ? 1 : 2), spacing: 12) {
                    ForEach(screens, id: \.displayID) { screen in
                        let name = screen.nsScreen?.localizedName ?? ("Display ".local + "\(screen.displayID)")
                        Button { selected = screen } label: {
                            VStack(spacing: 8) {
                                Image(nsImage: thumbnails[screen.displayID] ?? .unknowScreen)
                                    .resizable().scaledToFit()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: single ? 320 : 148)
                                Text(name).lineLimit(1)
                            }
                        }
                        .buttonStyle(RecordingTargetStyle(isSelected: screen == selected))
                    }
                }
                .padding(8)
            }
        }
        .task(id: refreshID) { await loadScreens() }
    }
    
    @MainActor
    private func loadScreens() async {
        selected = nil
        screens = []
        thumbnails = [:]
        guard let content = await SCContext.updateAvailableContent(onScreenWindowsOnly: true), !Task.isCancelled else { return }
        screens = content.displays
        let excluded = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let previewSize = screens.count == 1 ? CGSize(width: 1344, height: 756) : CGSize(width: 640, height: 360)
        for screen in content.displays {
            let rect = screen.frame
            let filter = SCContentFilter(display: screen, excludingApplications: excluded, exceptingWindows: [])
            let image = await captureThumbnail(filter: filter, size: rect.size, fitting: previewSize) {
                NSImage.createScreenShot(in: rect)
            }
            guard !Task.isCancelled else { return }
            thumbnails[screen.displayID] = image
        }
    }

    func startRecording() {
        closeAllWindow()
        if let screen = selected {
            appDelegate.createCountdownPanel(screen: screen) {
                SCContext.autoStop = autoStop
                appDelegate.prepRecord(type: "display", screens: screen, windows: nil, applications: nil)
            }
        }
    }
}

func captureThumbnail(filter: SCContentFilter, size: CGSize, fitting bounds: CGSize, legacyCapture: @Sendable () -> NSImage?) async -> NSImage? {
    let scale = min(1, bounds.width / size.width, bounds.height / size.height)
    let size = CGSize(width: max(1, floor(size.width * scale)), height: max(1, floor(size.height * scale)))
    if #available(macOS 14, *) {
        let configuration = SCStreamConfiguration()
        configuration.width = Int(size.width)
        configuration.height = Int(size.height)
        configuration.showsCursor = false
        let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        return image.map { NSImage(cgImage: $0, size: .zero) }
    }
    guard let image = legacyCapture() else { return nil }
    let thumbnail = NSImage(size: size)
    thumbnail.lockFocus()
    image.draw(in: NSRect(origin: .zero, size: size))
    thumbnail.unlockFocus()
    return thumbnail
}
