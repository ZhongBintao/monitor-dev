#if os(macOS)
import SwiftUI
import Charts
import Pulse

private enum Page: String, CaseIterable {
    case day = "日览", keyboard = "键盘热力图", trends = "趋势", focus = "专注", settings = "数据与隐私"
    var symbol: String {
        switch self {
        case .day: return "sun.max"
        case .keyboard: return "keyboard"
        case .trends: return "chart.xyaxis.line"
        case .focus: return "timer"
        case .settings: return "lock.shield"
        }
    }
}

struct Dashboard: View {
    @ObservedObject var model: Desktop
    @State private var page: Page? = .day
    @State private var confirm = false
    @State private var hovered: String?
    @StateObject private var clock = FocusClock()
    private var report: Review { model.review }
    private var stats: DayStats { report.current }

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, id: \.self, selection: $page) { section in
                Label(section.rawValue, systemImage: section.symbol).tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 166, ideal: 186)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 12) {
                    if clock.running { Text(clock.display).monospacedDigit() }
                    if model.demo { Label("演示数据", systemImage: "eye") }
                    else {
                        Button(action: model.toggle) {
                            Label(model.recording ? "暂停记录" : "开始记录",
                                  systemImage: model.recording ? "pause.fill" : "play.fill")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent)
                        Text(model.recording ? "仅在本机记录" : "已暂停").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding()
            }
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text((page ?? .day).rawValue).font(.largeTitle.bold())
                    if page != .settings && page != .focus { filters }
                    switch page ?? .day {
                    case .day: overview
                    case .keyboard: keyboard
                    case .trends: trends
                    case .focus: FocusPanel(clock: clock)
                    case .settings: privacy
                    }
                }.padding(24).frame(maxWidth: 1120, alignment: .leading)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .tint(.blue)
        .onChange(of: page) { _, newPage in
            if newPage == .keyboard && model.filter == .pointer { model.filter = .keys }
        }
    }

    private var filters: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
            DatePicker("日期", selection: $model.date, in: ...Date(), displayedComponents: .date).labelsHidden()
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
                .disabled(Calendar.current.isDateInToday(model.date))
            Button("今天") { model.date = Date() }
            Spacer()
            if page != .keyboard {
                Picker("输入", selection: $model.filter) {
                    ForEach(InputFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(width: 125)
            }
            Picker("时段", selection: $model.period) {
                Text("全天").tag(-1)
                Text("凌晨 00–06").tag(0)
                Text("上午 06–12").tag(1)
                Text("下午 12–18").tag(2)
                Text("晚间 18–24").tag(3)
            }.labelsHidden().frame(width: 120)
        }
    }

    private func shift(_ offset: Int) {
        let d = Calendar.current.date(byAdding: .day, value: offset, to: model.date)!
        model.date = min(d, Date())
    }

    private func metric(_ label: String, _ value: Int, _ suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value.formatted()).font(.title.bold()).monospacedDigit()
                Text(suffix).foregroundStyle(.secondary).font(.caption)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var overview: some View {
        let s = stats
        let previous = report.days[report.dates[26]]?.active ?? 0
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                metric("活跃时间", s.active, "分钟")
                metric("最长连续", s.longest, "分钟")
                if model.filter == .pointer {
                    metric("点击", s.totals["click"] ?? 0, "次")
                    metric("滚动", s.totals["scroll"] ?? 0, "次")
                } else {
                    metric("键盘输入", s.keyboard, "次")
                    metric("组合键", s.totals["shortcut"] ?? 0, "次")
                }
            }.panel()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("输入节奏", systemImage: "waveform").font(.headline)
                    Spacer()
                    Text("较前一天 \(s.active - previous) 分钟").foregroundStyle(.secondary)
                }
                bars(s.bins, divisor: 4)
                HStack {
                    if let i = s.bins.firstIndex(of: s.bins.max() ?? 0), s.active > 0 {
                        Text(String(format: "高峰 %02d:%02d · %d 次 / 15 分钟", i/4, i%4*15, s.bins[i]))
                    } else { Text("该时段暂无记录") }
                    Spacer()
                    if let end = s.end {
                        Text("最长连续 \(end.addingTimeInterval(Double(-60*s.longest)), style: .time) – \(end, style: .time)")
                    }
                }.foregroundStyle(.secondary)
            }.panel()
            if model.filter != .pointer { keyboard }
            distribution
            calendar(7)
        }
    }

    private func bars(_ values: [Int], divisor: Int) -> some View {
        Chart(values.indices, id: \.self) { index in
            BarMark(x: .value("时间", (Double(index)+0.5)/Double(divisor)),
                    y: .value("数量", values[index]), width: .fixed(divisor == 4 ? 5 : 15))
                .foregroundStyle(Color.blue.gradient).cornerRadius(3)
        }
        .chartXScale(domain: 0...24)
        .chartXAxis {
            AxisMarks(values: [0,4,8,12,16,20,24]) { value in
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0):00") }
            }
        }.frame(height: 140)
    }

    private var keyboard: some View {
        let keys = stats.keys
        let top = keys.keys.sorted { (keys[$0] ?? 0) > (keys[$1] ?? 0) }.prefix(5)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("MacBook · US ANSI", systemImage: "keyboard").font(.headline)
                Spacer()
                Text("低频").font(.caption)
                ForEach(1...5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(Theme.keyboardRamp[i]).frame(width: 16, height: 12)
                }
                Text("高频").font(.caption)
            }
            KeyboardHeatmapView(values: keys, emphasizedKeyID: hovered, tooltip: { id in
                "\(ComboKeyBuilder.keyLabel(for: id)) · \(keys[id] ?? 0) 次"
            })
            if keys.isEmpty { Text("暂无逐键记录，旧版分类数据不含键位信息。").foregroundStyle(.secondary) }
            else {
                HStack {
                    Text("常用键").foregroundStyle(.secondary)
                    ForEach(Array(top), id: \.self) { id in
                        Text("\(ComboKeyBuilder.keyLabel(for: id))  \(keys[id] ?? 0)")
                            .font(.caption.monospacedDigit()).padding(6)
                            .background(.quaternary, in: Capsule())
                            .onHover { hovered = $0 ? id : nil }
                    }
                }
            }
        }.panel()
    }

    private var distribution: some View {
        let names = ["左手区","右手区","空格","回车与删除","其他键","组合键","点击","滚动"]
        return VStack(alignment: .leading) {
            Text("输入分布 · 共 \(stats.inputs) 次").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                ForEach(Action.allCases.indices, id: \.self) { i in
                    LabeledContent(names[i], value: String(stats.totals[Action.allCases[i].rawValue] ?? 0))
                        .padding(6)
                }
            }
        }.panel()
    }

    private func calendar(_ count: Int) -> some View {
        let dates = Array(report.dates.suffix(count))
        let peak = max(1, dates.map { report.days[$0]?.active ?? 0 }.max() ?? 0)
        return VStack(alignment: .leading, spacing: 12) {
            Text("近 \(count) 天 · 活跃分钟").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
                ForEach(dates, id: \.self) { day in
                    let n = report.days[day]?.active ?? 0
                    Button {
                        model.date = day
                        page = .day
                    } label: {
                        VStack(spacing: 6) {
                            Text(day.formatted(.dateTime.month(.defaultDigits).day())).font(.caption)
                            Text(n.formatted()).font(.headline.monospacedDigit())
                        }.frame(maxWidth: .infinity).padding(.vertical,10)
                            .background(Color.blue.opacity(0.05 + 0.55 * Double(n)/Double(peak)),
                                        in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                }
            }
        }.panel()
    }

    private var trends: some View {
        let t = report.trend
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                metric("活跃天数", t.active, "天")
                metric("最长连续", t.best, "天")
                metric("累计活跃", t.total, "分钟")
                metric("单日最高", t.peak, "分钟")
            }.panel()
            calendar(28)
            VStack(alignment: .leading, spacing: 14) {
                Text("各小时累计活跃分钟").font(.headline)
                bars(t.hours, divisor: 1)
                Text("工作日日均 \(t.weekdays/20) 分钟　 周末日均 \(t.weekends/8) 分钟")
            }.panel()
            HStack {
                metric("近 7 天", t.week, "分钟")
                metric("前 7 天", t.previous, "分钟")
                metric("变化", t.week - t.previous, "分钟")
            }.panel()
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("本机存储", systemImage: "lock.shield").font(.headline)
            Text("默认暂停。开启后按分钟统计输入类别，按小时统计物理键位次数。不会保存输入文本、按键顺序、应用名称或屏幕坐标。")
            Text("使用美式键位映射，不区分内置和外接设备。系统安全输入、部分媒体键及 Touch ID 可能无法统计。滚动间隔小于 450 毫秒合并计数。")
            Text("关闭窗口后菜单栏仍可打开应用。退出应用停止记录。导出文件为明文，包含历史键位频率。")
            HStack {
                Button("导出 JSON", action: model.exportData)
                Button("清空记录", role: .destructive) { confirm = true }.disabled(model.demo)
            }
        }.panel()
        .alert("清空当前数据库并暂停记录？", isPresented: $confirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive, action: model.clear)
        } message: { Text("原始旧版文件及已导出的文件会保留。") }
    }
}

private extension View {
    func panel() -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.quaternary, lineWidth: 1))
    }
}
#endif
