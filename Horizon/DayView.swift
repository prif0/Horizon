import SwiftUI
import Charts

struct DayRoute: Hashable {
    let offset: Int
    let metric: Metric
    let source: String
    var focus: Date? = nil
}

struct DayView: View {
    let data: Forecast
    let place: Place
    let imperial: Bool
    @State private var day: Int
    @State private var metric: Metric
    @State private var quarter: Bool
    @State private var focus: Date?
    @State private var history: History?
    @State private var failed = false
    @State private var retry = 0
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize

    init(data: Forecast, place: Place, imperial: Bool, route: DayRoute) {
        self.data = data
        self.place = place
        self.imperial = imperial
        _day = State(initialValue: route.offset)
        _metric = State(initialValue: route.metric)
        _quarter = State(initialValue: route.metric == .amount)
        _focus = State(initialValue: route.focus)
    }

    private var useQuarter: Bool { quarter && metric != .chance && history?.minutely_15 != nil }
    private var step: Double { useQuarter ? 900 : 3600 }
    private var date: Date { data.date(day) }
    private var accent: Color {
        switch metric {
        case .temperature, .feels: .yellow
        case .amount, .chance: .cyan
        default: .mint
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(data.stamp(date, "EEEE, MMM d")).font(.largeTitle.weight(.black))
                    .minimumScaleFactor(0.75).contentTransition(.interpolate)
                days
                metrics
                if let history {
                    let series = history.points(day: date, calendar: data.calendar, now: data.reference,
                                                metric: metric, quarter: useQuarter, imperial: imperial)
                    if series.contains(where: { $0.value != nil }) {
                        // Scrubbing only invalidates the plot, not the full readings list.
                        PlotSelection(initial: focus) { cursor in
                            plot(series, cursor: cursor)
                        }.id(day)
                        summary(series)
                        readings(series)
                    } else {
                        Text("No values returned for this day.")
                        if useQuarter { Button("Show hourly") { quarter = false } }
                    }
                } else if failed {
                    ContentUnavailableView {
                        Label("Chart unavailable", systemImage: "chart.xyaxis.line")
                    } actions: { Button("Retry") { retry += 1 } }
                } else {
                    ProgressView("Loading history and forecast").frame(maxWidth: .infinity, minHeight: 200)
                }
            }.padding(.horizontal,16).padding(.bottom,24).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .navigationTitle(place.shortName).navigationBarTitleDisplayMode(.inline)
        .background(LinearGradient(colors: data.sky(nil).palette, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
        .foregroundStyle(.white).tint(.white)
        .task(id: retry) {
            failed = false
            do { history = try await History.load(place) }
            catch { if !Task.isCancelled { failed = true } }
        }
    }

    private var days: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(-7...6, id: \.self) { i in
                        Button {
                            withAnimation(reduced ? nil : .snappy) { day = i; focus = nil }
                        } label: {
                            VStack(spacing: 5) {
                                Text(i == 0 ? "Today" : data.stamp(data.date(i),"EEE")).font(.caption.bold())
                                Text(data.stamp(data.date(i),"d")).font(.title3.bold())
                            }.frame(minWidth: 46, minHeight: 62)
                                .foregroundStyle(i == day ? Color.black : .white)
                                .background {
                                    if day == i { Capsule().fill(.white).matchedGeometryEffect(id: "day", in: selection) }
                                }
                        }.buttonStyle(.plain).id(i).accessibilityAddTraits(i == day ? .isSelected : [])
                    }
                }
            }.onAppear { proxy.scrollTo(day, anchor: .center) }
                .onChange(of: day) { _, d in withAnimation(reduced ? nil : .smooth) { proxy.scrollTo(d, anchor: .center) } }
        }
    }

    private var metrics: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(Metric.allCases) { m in
                        Button { metric = m } label: {
                            Label(m.rawValue, systemImage: m.symbol).font(.subheadline.bold())
                                .foregroundStyle(m == metric ? accent : .white)
                                .frame(minHeight: 44)
                                .overlay(alignment: .bottom) {
                                    if metric == m {
                                        Capsule().fill(accent).frame(height: 3).matchedGeometryEffect(id: "metric", in: selection)
                                    }
                                }
                        }.id(m).accessibilityAddTraits(m == metric ? .isSelected : [])
                    }
                }
            }.onAppear { proxy.scrollTo(metric, anchor: .center) }
                .onChange(of: metric) { _, m in withAnimation(reduced ? nil : .snappy) { proxy.scrollTo(m, anchor: .center) } }
        }
    }

    private func label(_ point: Reading) -> String {
        point.value.map { metric.label($0, imperial: imperial) } ?? "—"
    }

    private func timestamp(_ p: Reading) -> String {
        let start = data.stamp(p.date, "HH:mm")
        return metric.interval ? start + "–" + data.stamp(p.date.addingTimeInterval(step), "HH:mm") : start
    }

    private func plot(_ series: [Reading], cursor: Binding<Date?>) -> some View {
        let target = cursor.wrappedValue ?? (day == 0 ? data.reference : date.addingTimeInterval(43200))
        let i = min(series.count - 1, max(0, Int(target.timeIntervalSince(date) / step)))
        let current = series[i]
        return VStack(alignment: .leading, spacing: 12) {
            if metric != .chance && history?.minutely_15 != nil {
                Picker("Interval", selection: $quarter) {
                    Text("15 min").tag(true)
                    Text("Hourly").tag(false)
                }.pickerStyle(.segmented)
            }
            ViewThatFits(in: .horizontal) {
                HStack { value(current); Spacer(); time(current) }
                VStack(alignment: .leading) { value(current); time(current) }
            }
            graph(series, current: current, cursor: cursor)
            HStack {
                Label("History", systemImage: "circle.lefthalf.filled").foregroundStyle(.white.opacity(0.78))
                Spacer()
                Label("Forecast", systemImage: "circle.fill").foregroundStyle(accent)
            }.font(.caption.bold())
        }.padding(.top, 10).weatherPanel()
    }

    private func value(_ p: Reading) -> some View {
        Text(label(p)).font(.largeTitle.weight(.black)).monospacedDigit().fixedSize(horizontal: true, vertical: false)
    }
    private func time(_ p: Reading) -> some View {
        VStack(alignment: .trailing) {
            Text(timestamp(p)).bold()
            Text(p.past ? "Model history" : "Forecast").font(.caption)
        }.fixedSize(horizontal: true, vertical: false)
    }

    private func graph(_ series: [Reading], current: Reading, cursor: Binding<Date?>) -> some View {
        let stride = (useQuarter ? 4 : 1) * (typeSize.isAccessibilitySize ? 12 : 6)
        let ticks = series.indices.filter { $0.isMultiple(of: stride) && $0 < series.count - stride/2 }
        let y = series.compactMap(\.value)
        let low = y.min() ?? 0
        let high = y.max() ?? 0
        let base = metric.interval || metric == .humidity || metric == .wind ? 0 : floor(low - 1)
        let unitFloor = metric == .amount ? (imperial ? 0.02 : 0.5) : 1.0
        let upper = max(base + unitFloor, high + (metric == .amount ? high * 0.08 : 1))
        let top = metric == .chance || metric == .humidity ? 100 : upper
        return Chart {
            ForEach(series) { p in
                if let v = p.value {
                    if metric == .amount {
                        BarMark(x: .value("Time", p.id), y: .value("Amount", v), width: .ratio(0.85))
                            .cornerRadius(2).foregroundStyle(p.past ? Color.white.opacity(0.68) : accent)
                    } else {
                        LineMark(x: .value("Time", p.id), y: .value(metric.rawValue, v))
                            .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 3))
                            .foregroundStyle(accent)
                        if p.past {
                            PointMark(x: .value("Time", p.id), y: .value(metric.rawValue, v))
                                .symbolSize(12).foregroundStyle(.white)
                        }
                    }
                }
            }
            if let first = series.first(where: { !$0.past }), first.id > 0 {
                RuleMark(x: .value("Forecast starts", first.id))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3,4])).foregroundStyle(.white.opacity(0.6))
            }
            RuleMark(x: .value("Selected", current.id)).foregroundStyle(.white.opacity(0.85))
            if let v = current.value {
                PointMark(x: .value("Selected", current.id), y: .value("Value", v)).symbolSize(75).foregroundStyle(.white)
            }
        }
        .chartYScale(domain: base...top)
        .chartXScale(domain: 0...(series.count-1), range: .plotDimension(startPadding: 7, endPadding: 7))
        .chartXAxis {
            AxisMarks(values: ticks) { tick in
                AxisGridLine()
                if let i = tick.as(Int.self), series.indices.contains(i) {
                    AxisValueLabel { Text(data.stamp(series[i].date, "HH:mm")).font(.caption2.monospacedDigit()).lineLimit(1) }
                }
            }
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) }
        .chartXSelection(value: Binding<Int?>(get: { current.id }, set: { index in
            if let index, series.indices.contains(index) { cursor.wrappedValue = series[index].date }
        }))
        .frame(height: 195)
        .sensoryFeedback(.selection, trigger: current.id / (useQuarter ? 4 : 1))
    }

    private func summary(_ points: [Reading]) -> some View {
        let values = points.compactMap(\.value)
        return VStack(alignment: .leading, spacing: 8) {
            if metric == .amount {
                LabeledContent(values.count == points.count ? "Day total" : "Partial total",
                               value: metric.label(values.reduce(0,+), imperial: imperial)).font(.headline)
                if let first = points.first(where: { !$0.past && ($0.value ?? 0) > 0 }) {
                    Text("First wet interval ahead · " + timestamp(first))
                }
            }
            if let peak = points.max(by: { ($0.value ?? -.infinity) < ($1.value ?? -.infinity) }) {
                Text("Peak \(label(peak)) at \(timestamp(peak))").font(.subheadline.bold())
            }
            Text("Times in \(data.timezone.replacingOccurrences(of: "_", with: " ")). Past values are model estimates. " +
                 (metric == .chance ? "Precipitation probability is hourly." : useQuarter ? "15-minute values may be interpolated from hourly models." : ""))
                .font(.footnote).foregroundStyle(.white.opacity(0.82))
            Link("Open-Meteo ↗", destination: URL(string: "https://open-meteo.com/")!).font(.caption.bold())
        }.padding(.top, 10).weatherPanel()
    }

    private func readings(_ points: [Reading]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(points) { p in
                HStack {
                    Text(timestamp(p)).monospacedDigit()
                    Spacer()
                    Text(label(p)).bold().foregroundStyle(p.past ? .white : accent)
                }.font(.subheadline).frame(minHeight: 44)
                Divider()
            }
        }.weatherPanel()
    }
}

private struct PlotSelection<Content: View>: View {
    @State private var selected: Date?
    let content: (Binding<Date?>) -> Content

    init(initial: Date?, @ViewBuilder content: @escaping (Binding<Date?>) -> Content) {
        _selected = State(initialValue: initial)
        self.content = content
    }

    var body: some View { content($selected) }
}
