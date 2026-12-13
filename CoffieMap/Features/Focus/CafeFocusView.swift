import AVFoundation
import Combine
import SwiftUI

private enum FocusTimerMode: String, CaseIterable, Identifiable {
    case pomodoro25
    case stopwatch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pomodoro25: "25 分钟番茄"
        case .stopwatch: "自由正向计时"
        }
    }
}

/// FocusPomo-inspired minimalist distraction-free Cafe Focus ring timer with optional soft brown-noise ambience.
struct CafeFocusView: View {
    let spot: CafeSpot
    let onCompleteAndCheckIn: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var timerMode: FocusTimerMode = .pomodoro25
    @State private var isRunning = true
    @State private var elapsedSeconds: Int = 0
    @State private var isAmbientSoundOn = false
    @State private var soundGenerator = CafeAmbientNoisePlayer()

    private let pomodoroTargetSeconds = 25 * 60
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var displayedSeconds: Int {
        switch timerMode {
        case .pomodoro25: max(0, pomodoroTargetSeconds - elapsedSeconds)
        case .stopwatch: elapsedSeconds
        }
    }

    private var ringProgress: Double {
        switch timerMode {
        case .pomodoro25:
            return min(1.0, Double(elapsedSeconds) / Double(pomodoroTargetSeconds))
        case .stopwatch:
            return Double(elapsedSeconds % 60) / 60.0
        }
    }

    var body: some View {
        ZStack {
            CoffeeTheme.canvas.ignoresSafeArea()

            VStack(spacing: 28) {
                // Minimal top bar
                HStack {
                    Button {
                        soundGenerator.stop()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(CoffeeTheme.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(CoffeeTheme.surfaceSecondary)
                            .clipShape(Circle())
                    }

                    Spacer()

                    Button {
                        HapticsManager.shared.selection()
                        isAmbientSoundOn.toggle()
                        if isAmbientSoundOn {
                            soundGenerator.start()
                        } else {
                            soundGenerator.stop()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isAmbientSoundOn ? "speaker.wave.2.fill" : "speaker.slash")
                                .font(.system(size: 12, weight: .semibold))
                            Text(isAmbientSoundOn ? "咖啡馆雨声 · 开" : "白噪音")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(isAmbientSoundOn ? .white : CoffeeTheme.textPrimary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(isAmbientSoundOn ? CoffeeTheme.roastAccent : CoffeeTheme.surfaceSecondary)
                        .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                // Cafe title header
                VStack(spacing: 6) {
                    Text("正在此店享受慢时光")
                        .font(.system(size: 12, weight: .medium))
                        .tracking(1.2)
                        .foregroundStyle(CoffeeTheme.textSecondary)
                    Text(spot.name)
                        .font(CoffeeTheme.editorialTitle(24))
                        .foregroundStyle(CoffeeTheme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(spot.regionSummary)
                        .font(.system(size: 13))
                        .foregroundStyle(CoffeeTheme.textSecondary)
                }
                .padding(.horizontal, 24)

                // Mode switcher
                Picker("计时方式", selection: $timerMode) {
                    ForEach(FocusTimerMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
                .onChange(of: timerMode) { _, _ in
                    HapticsManager.shared.selection()
                }

                Spacer()

                // FocusPomo-style Ultra-Clean Thin Progress Ring
                ZStack {
                    Circle()
                        .stroke(CoffeeTheme.borderSubtle.opacity(0.6), lineWidth: 5)
                        .frame(width: 248, height: 248)

                    Circle()
                        .trim(from: 0, to: max(0.02, ringProgress))
                        .stroke(
                            CoffeeTheme.roastAccent,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .frame(width: 248, height: 248)
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.4), value: ringProgress)

                    VStack(spacing: 8) {
                        Text(formatClock(displayedSeconds))
                            .font(.system(size: 50, weight: .light, design: .monospaced).monospacedDigit())
                            .foregroundStyle(CoffeeTheme.textPrimary)

                        HStack(spacing: 5) {
                            Circle()
                                .fill(isRunning ? CoffeeTheme.openGreen : CoffeeTheme.caramel)
                                .frame(width: 7, height: 7)
                            Text(isRunning ? "专注沉浸中" : "已暂停")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(CoffeeTheme.textSecondary)
                        }
                    }
                }

                Spacer()

                // Clean two-button bottom controls
                HStack(spacing: 12) {
                    Button {
                        HapticsManager.shared.lightTap()
                        isRunning.toggle()
                    } label: {
                        Label(isRunning ? "暂停" : "继续", systemImage: isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CoffeeTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(CoffeeTheme.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(CoffeeTheme.borderSubtle, lineWidth: 0.8))
                    }

                    Button {
                        HapticsManager.shared.success()
                        soundGenerator.stop()
                        let recorded = max(60, elapsedSeconds)
                        dismiss()
                        onCompleteAndCheckIn(recorded)
                    } label: {
                        Label("结束并落豆打卡", systemImage: "cup.and.saucer.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(CoffeeTheme.roastAccent)
                            .clipShape(Capsule())
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.bottom, 26)
            }
        }
        .onReceive(ticker) { _ in
            guard isRunning else { return }
            elapsedSeconds += 1
            if timerMode == .pomodoro25 && elapsedSeconds == pomodoroTargetSeconds {
                HapticsManager.shared.success()
                isRunning = false
            }
        }
        .onDisappear {
            soundGenerator.stop()
        }
    }

    private func formatClock(_ totalSeconds: Int) -> String {
        let mins = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%02d : %02d", mins, secs)
    }
}

/// Lightweight synthesized warm brown-noise ambient sound (rain / soft cafe murmur, zero bundled audio assets).
@MainActor
final class CafeAmbientNoisePlayer {
    private var engine: AVAudioEngine?

    func start() {
        guard engine == nil else { return }
        let audioEngine = AVAudioEngine()
        let mainMixer = audioEngine.mainMixerNode
        let format = mainMixer.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { return }

        var lastOut: Float = 0.0
        let source = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let white = Float.random(in: -1...1)
                lastOut = (lastOut + (0.025 * white)) / 1.025
                let sample = lastOut * 0.16
                for buffer in ablPointer {
                    let buf: UnsafeMutableBufferPointer<Float> = UnsafeMutableBufferPointer(buffer)
                    buf[frame] = sample
                }
            }
            return noErr
        }

        audioEngine.attach(source)
        audioEngine.connect(source, to: mainMixer, format: format)
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            try audioEngine.start()
            self.engine = audioEngine
        } catch {
            // Silently ignore audio start failure in headless simulator
        }
    }

    func stop() {
        engine?.stop()
        engine = nil
    }
}
