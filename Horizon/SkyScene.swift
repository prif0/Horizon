import SwiftUI

/// Blender renders have a shared camera and lighting rig. Layers use point sizes
/// instead of device pixels so the numeral spacing scales with the viewport.
struct SkyScene: View {
    let sky: Sky
    let temperature: String
    @AppStorage("puffLevel") private var puff = 0.8
    @State private var expanded = false
    @State private var reaction = 0
    @State private var pointer = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            Button {
                reaction += 1
                withAnimation(reduced ? nil : .spring(duration: 0.44, bounce: 0.17)) {
                    expanded.toggle()
                }
            } label: {
                sculpture
                    .aspectRatio(1.97, contentMode: .fit).frame(maxHeight: 252)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LiftStyle(pointer: pointer))
            #if DEBUG && targetEnvironment(simulator)
            .onAppear { expanded = ProcessInfo.processInfo.environment["HORIZON_PAGE"] == "puff" }
            #endif
            .onHover { pointer = $0 }
            .accessibilityLabel(temperature + ", " + sky.condition)
            .accessibilityHint(expanded ? "Hide puff controls" : "Adjust puff print")
            .accessibilityIdentifier("sculpture")
            .sensoryFeedback(.impact(weight: .light), trigger: reaction)
            if expanded {
                PuffControls().padding(.vertical, 10).weatherPanel()
                    .transition(reduced ? .opacity : .scale(scale: 0.92, anchor: .top).combined(with: .opacity))
                    .padding(.bottom, 10)
            }
        }
    }

    private var sculpture: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let digits = temperature.filter { $0 != "°" }
            let size = min(h * 0.84, w * 0.75 / (CGFloat(digits.count) * 0.755 + 0.27))
            let right = w * 0.815
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0/24, paused: reduced || phase != .active)) { tick in
                    let time = reduced ? 0 : tick.date.timeIntervalSinceReferenceDate
                    Canvas { context, canvas in
                        let rain = ["rain","thunder"].contains(sky.art)
                        let snow = sky.art == "snow"
                        for i in 0..<58 {
                            let seed = Double(i)
                            let x = (seed * 0.618033).truncatingRemainder(dividingBy: 1)
                            let y = (seed * 0.3711 + time * (rain ? 0.82 : snow ? 0.13 : 0)).truncatingRemainder(dividingBy: 1)
                            let px = x * canvas.width - (rain ? y*28 : 0)
                            let py = y * canvas.height
                            let alpha = max(0, sin(.pi*y)) * (rain || snow ? 0.55 : 0.35 + 0.25 * cos(seed + time))
                            if rain {
                                var path = Path()
                                path.move(to: CGPoint(x: px,y: py))
                                path.addLine(to: CGPoint(x: px-2,y: py+12))
                                context.stroke(path, with: .color(.white.opacity(alpha)), lineWidth: 1)
                            } else if !sky.daylight || snow {
                                let r = i.isMultiple(of: 7) ? 3.4 : 1.6
                                context.fill(Path(ellipseIn: CGRect(x:px,y:py,width:r,height:r)), with: .color(.white.opacity(alpha)))
                            }
                        }
                    }
                }
                WeatherArt(code: 3)
                    .frame(width: w * 0.55).opacity(0.21)
                    .position(x: 0.01*w, y: 0.75*h)
                WeatherArt(code: 3)
                    .frame(width: w * 0.31).opacity(0.14)
                    .position(x: w, y: 0.16*h)
                Group {
                    if let degree = RenderedArt.image("degree"),
                       digits.allSatisfy({ RenderedArt.image($0 == "-" ? "minus" : String($0)) != nil }) {
                        numeralRow(digits: digits, size: size, degree: degree)
                    } else {
                        Text(temperature).font(.system(size: size * 0.94, weight: .heavy, design: .rounded))
                    }
                }
                .shadow(color: Color.black.opacity(0.22), radius: 7 + puff * 5, x: 0, y: 5 + puff * 9)
                .position(x: w*0.40,y: h*0.48)
                WeatherArt(code: sky.code, day: sky.daylight)
                    .frame(width: min(w*0.42,h*0.86))
                    .rotationEffect(.degrees(sky.art == "sun" ? -9 : 0))
                    .shadow(color: Color.black.opacity(0.22), radius: 10, y: 10)
                    .modifier(Pop(trigger: reaction, index: 3))
                    .animation(reduced ? nil : .smooth(duration: 0.32), value: sky.art)
                    .position(x: right, y: h*0.59)
            }
        }

    }

    private func numeralRow(digits: String, size: CGFloat, degree: UIImage) -> some View {
        HStack(alignment: .top, spacing: -size * (0.042 - 0.048 * puff)) {
            ForEach(Array(digits.enumerated()), id: \.offset) { index, value in
                let name = value == "-" ? "minus" : String(value)
                if let image = RenderedArt.image(name) {
                    glyph(name, fallback: image)
                        .frame(width: size * (value == "1" ? 0.59 : 0.738), height: size)
                        .modifier(Pop(trigger: reaction, index: index))
                }
            }
            glyph("degree", fallback: degree)
                .modifier(Pop(trigger: reaction, index: digits.count))
                .frame(width: size * 0.43, height: size * 0.57)
                .offset(x: -0.086*size, y: -0.083*size)
                .frame(width: size*0.24, alignment: .leading)
        }
    }

    private func glyph(_ name: String, fallback: UIImage) -> some View {
        ZStack {
            Image(uiImage: fallback).resizable().scaledToFit()
            if let puffed = RenderedArt.image("puff_" + name) {
                Image(uiImage: puffed).resizable().scaledToFit().opacity(puff)
            }
        }
        .scaleEffect(0.95 + puff * 0.05)
        .id(name).transition(.opacity)
        .animation(reduced ? nil : .smooth(duration: 0.22), value: name)
    }
}

struct PuffControls: View {
    @AppStorage("puffLevel") private var puff = 0.8
    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Label("Puff print", systemImage: "cloud.fill")
                Spacer()
                Text(puff, format: .percent.precision(.fractionLength(0))).monospacedDigit()
            }.font(.headline)
            Slider(value: $puff, in: 0...1).tint(.cyan).accessibilityLabel("Puff print")
            HStack { Text("Soft"); Spacer(); Text("Extra puffy") }.font(.caption)
        }
    }
}

struct LiftStyle: ButtonStyle {
    var pointer = false
    var depth: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        let raised = !reduced && (pointer || configuration.isPressed)
        configuration.label
            .scaleEffect(raised ? 1 + 0.035 * depth : 1)
            .offset(y: raised ? -8 * depth : 0)
            .brightness(configuration.isPressed ? 0.065 : 0)
            .animation(reduced ? nil : .spring(duration: raised ? 0.19 : 0.38, bounce: raised ? 0.06 : 0.26), value: raised)
    }
}

private struct Pop: ViewModifier {
    let trigger: Int
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduced
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: CGFloat.zero, trigger: reduced ? 0 : trigger) { view, lift in
            view.scaleEffect(x: 1 - lift * 0.032, y: 1 + lift * 0.055)
                .rotationEffect(.degrees(Double(lift) * (index.isMultiple(of: 2) ? -4 : 4)))
                .offset(y: -lift * 13)
        } keyframes: { _ in
            LinearKeyframe(CGFloat.zero, duration: Double(index) * 0.038)
            CubicKeyframe(CGFloat(-0.34), duration: 0.07)
            SpringKeyframe(CGFloat(1), duration: 0.21, spring: .bouncy)
            SpringKeyframe(CGFloat.zero, duration: 0.39, spring: .bouncy)
        }
    }
}
