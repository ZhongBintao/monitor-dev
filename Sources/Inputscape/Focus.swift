#if os(macOS)
import SwiftUI

final class FocusClock: ObservableObject {
    @Published var duration = 1500
    @Published var left = 1500
    @Published var rounds = 0
    @Published var deadline: Date?
    private var timer: Timer?
    var running: Bool { deadline != nil }
    var display: String { String(format: "%02d:%02d", left/60, left%60) }

    func reset(_ minutes: Int) {
        timer?.invalidate()
        deadline = nil
        duration = minutes * 60
        left = duration
    }

    func toggle() {
        if running {
            tick()
            deadline = nil
            timer?.invalidate()
        } else {
            if left == 0 { reset(duration == 300 ? 25 : 5) }
            deadline = Date().addingTimeInterval(Double(left))
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        }
    }

    private func tick() {
        guard let deadline else { return }
        let seconds = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
        if seconds != left { left = seconds }
        if seconds == 0 {
            timer?.invalidate()
            self.deadline = nil
            if duration != 300 { rounds += 1 }
            NSSound.beep()
        }
    }
}

struct FocusPanel: View {
    @ObservedObject var clock: FocusClock
    var body: some View {
        VStack(spacing: 28) {
            Picker("时长", selection: Binding(get: { clock.duration/60 }, set: clock.reset)) {
                ForEach([15,25,50], id: \.self) { Text("\($0) 分钟").tag($0) }
                Text("休息 5 分钟").tag(5)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 400)
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 12)
                Circle().trim(from: 0, to: CGFloat(clock.left)/CGFloat(clock.duration))
                    .stroke(Color.blue.gradient, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(clock.display).font(.system(size: 60, weight: .medium, design: .rounded)).monospacedDigit()
            }.frame(width: 280, height: 280)
            HStack {
                Button(clock.running ? "暂停" : clock.left == 0 ? (clock.duration == 300 ? "开始专注" : "开始休息") : "开始 / 继续",
                       action: clock.toggle).buttonStyle(.borderedProminent)
                Button("重置") { clock.reset(clock.duration/60) }
            }.controlSize(.large)
            Text("本次已完成 \(clock.rounds) 轮专注 · 无需开启输入记录").foregroundStyle(.secondary)
        }.padding(28).frame(maxWidth: .infinity)
    }
}
#endif
