import SwiftUI

/// Blender renders have a shared camera and lighting rig. Layers use point sizes
/// instead of device pixels so the numeral spacing scales with the viewport.
struct SkyScene: View {
    let sky: Sky
    let temperature: String
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let digits = temperature.filter { $0 != "°" }
            let size = min(h * 0.81, w / (CGFloat(digits.count) * 0.74 + 0.83))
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
                .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 14)
                .position(x: w*0.40,y: h*0.48)
                WeatherArt(code: sky.code, day: sky.daylight)
                    .frame(width: min(w*0.42,h*0.86))
                    .rotationEffect(.degrees(sky.art == "sun" ? -9 : 0))
                    .shadow(color: Color.black.opacity(0.22), radius: 10, y: 10)
                    .position(x: right, y: h*0.59)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(temperature)
    }

    private func numeralRow(digits: String, size: CGFloat, degree: UIImage) -> some View {
        HStack(alignment: .top, spacing: -size * 0.032) {
            ForEach(Array(digits.enumerated()), id: \.offset) { _, value in
                if let image = RenderedArt.image(value == "-" ? "minus" : String(value)) {
                    Image(uiImage: image).renderingMode(.original).resizable().scaledToFit()
                        .frame(width: size * (value == "1" ? 0.59 : 0.738), height: size)
                }
            }
            Image(uiImage: degree).renderingMode(.original).resizable().scaledToFit()
                .frame(width: size * 0.43, height: size * 0.57)
                .offset(x: -0.086*size, y: -0.083*size)
                .frame(width: size*0.24, alignment: .leading)
        }
    }
}
