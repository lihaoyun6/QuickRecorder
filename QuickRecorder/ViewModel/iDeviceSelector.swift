//
//  iDeviceSelector.swift
//  QuickRecorder
//
//  Created by apple on 2024/5/1.
//

import SwiftUI
import AVFoundation

extension AppDelegate {
    func startDeviceOverlayer(size: NSSize = NSSize(width: 200, height: 200)){
        guard let screen = SCContext.getScreenWithMouse() else { return }
        let frame = NSRect(x: (screen.visibleFrame.width-size.width)/2+screen.frame.minX, y: (screen.visibleFrame.height-size.height)/2+screen.frame.minY, width: size.width, height: size.height)
        deviceWindow.contentView = NSHostingView(rootView: SwiftCameraView(type: .idevice))
        deviceWindow.setFrame(frame, display: true)
        deviceWindow.contentView?.wantsLayer = true
        deviceWindow.contentView?.layer?.cornerRadius = 5
        deviceWindow.contentView?.layer?.masksToBounds = true
        deviceWindow.orderFront(self)
    }
}

struct iDevicePopoverView: View {
    var closePopover: () -> Void
    @State private var devices = SCContext.getiDevice()
    @State private var mute = false
    @State private var preset = AVCaptureSession.Preset.high
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if devices.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "iphone")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.mypurple)
                        .frame(width: 36, height: 36)
                        .background(Color.mypurple.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No Devices Found!").font(.headline)
                        Text("Connect your device via USB")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                ForEach(devices, id: \.uniqueID) { device in
                    Button {
                        closePopover()
                        closeAllWindow()
                        DispatchQueue.global().async {
                            AVOutputClass.shared.startRecording(with: device, mute: mute, preset: preset)
                        }
                    } label: {
                        Label(device.localizedName, systemImage: "iphone")
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.recordingControl)
                }
                Divider()
                HStack(spacing: 12) {
                    Toggle("Mute", isOn: $mute)
                        .toggleStyle(.checkbox)
                    Spacer(minLength: 0)
                    Picker("Preset", selection: $preset) {
                        Text("Low").tag(AVCaptureSession.Preset.low)
                        Text("Medium").tag(AVCaptureSession.Preset.medium)
                        Text("High").tag(AVCaptureSession.Preset.high)
                    }
                    .fixedSize()
                }
                .controlSize(.small)
                Text("If you are on a call, enable \"Mute\"")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(idealWidth: 240, maxWidth: 300, alignment: .leading)
    }
}

struct ActivityIndicator: View {
    
    @State var currentDegrees = 0.0
    
    let colorGradient = LinearGradient(gradient: Gradient(colors: [
        .secondary, .secondary.opacity(0.75), .secondary.opacity(0.5), .secondary.opacity(0.2), .clear
    ]), startPoint: .leading, endPoint: .trailing)
    
    var body: some View {
        Circle()
            .trim(from: 0.0, to: 0.85)
            .stroke(colorGradient, style: StrokeStyle(lineWidth: 3))
            .frame(width: 18, height: 18)
            .rotationEffect(Angle(degrees: currentDegrees))
            .onAppear {
                Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
                    withAnimation {
                        self.currentDegrees += 10
                    }
                }
            }
    }
}


