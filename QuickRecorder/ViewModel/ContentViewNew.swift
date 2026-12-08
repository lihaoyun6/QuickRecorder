//
//  ContentViewNew.swift
//  QuickRecorder
//
//  Created by apple on 2024/4/16.
//

import AVFoundation
import SwiftUI

struct RecordingModeButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .background {
                shape.fill(isHovering || configuration.isPressed
                           ? Color.mypurple.opacity(configuration.isPressed ? 0.22 : 0.13)
                           : Color.primary.opacity(0.045))
            }
            .overlay {
                if isFocused {
                    shape.strokeBorder(Color.mypurple, lineWidth: 2)
                }
            }
            .onHover { isHovering = $0 }
    }
}

struct LauncherMicrophone: View {
    var fromStatusBar: Bool

    @State private var microphones = SCContext.getMicrophone()
    @AppStorage("enableAEC") private var enableAEC = false
    @AppStorage("recordMic") private var recordMic = false
    @AppStorage("micDevice") private var micDevice = "default"

    var body: some View {
        HStack(spacing: 8) {
            Toggle("Microphone", isOn: $recordMic)
                .toggleStyle(.checkbox)
                .disabled(!fromStatusBar && microphones.isEmpty)
                .onChange(of: recordMic) { _ in Task { await SCContext.performMicCheck() } }
            Picker("Microphone", selection: $micDevice) {
                Text("Default").tag("default")
                ForEach(microphones, id: \.uniqueID) { input in
                    Text(input.localizedName).tag(input.localizedName)
                }
            }
            .labelsHidden()
            .frame(maxWidth: 124)
            .disabled(!recordMic)
            if recordMic && micDevice != "default" && enableAEC {
                Button(action: showMicrophoneCompatibilityWarning) {
                    Label("Compatibility Warning", systemImage: "exclamationmark.triangle")
                        .labelStyle(.iconOnly)
                }
                .help("Compatibility Warning")
            }
        }
        .onAppear {
            if !fromStatusBar && microphones.isEmpty { recordMic = false }
            if !microphones.contains(where: { $0.localizedName == micDevice }) { micDevice = "default" }
        }
    }
}

func showMicrophoneCompatibilityWarning() {
    let alert = createAlert(
        title: "Compatibility Warning".local,
        message: "The \"Acoustic Echo Cancellation\" is enabled, but it won't work on now.\n\nIf you need to use a specific input with AEC, set it to \"Default\" and select the device you want in System Preferences.\n\nOr you can start recording without AEC.".local,
        button1: "OK".local, button2: "System Preferences".local)
    if alert.runModal() == .alertSecondButtonReturn {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.sound?input")!)
    }
}
