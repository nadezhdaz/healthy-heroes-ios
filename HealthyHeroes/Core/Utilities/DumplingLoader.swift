import SwiftUI

struct DumplingLoader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt = Date()

    var size: CGFloat = 220

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || scenePhase != .active)) { timeline in
            DumplingLoaderArtwork(time: reduceMotion ? 0 : timeline.date.timeIntervalSince(startedAt))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Explicit images let the export renderer use the same artwork as the app.
struct DumplingLoaderArtwork: View {
    let time: TimeInterval
    var potImage = Image("DumplingLoaderPot")
    var dumplingImage = Image("DumplingLoaderDumpling")

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 300
            context.translateBy(x: (size.width - 300 * scale) / 2, y: (size.height - 300 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let phase = time * .pi * 2 / 10
            context.draw(potImage, in: CGRect(x: 0, y: 8, width: 300, height: 300))
            drawBubbles(in: context, phase: phase * 3)
            let sprite = context.resolve(dumplingImage)
            for index in 0..<6 {
                let offset = Double(index) * .pi / 3
                let angle = phase + offset + 0.02 * sin(phase * 3 + offset)
                let radius = 62 + 1.5 * sin(phase * 2 + offset)
                var dumpling = context
                dumpling.translateBy(x: 151 + cos(angle) * radius, y: 154 + sin(angle) * radius)
                drawContactShadow(in: dumpling)
                let spin = -phase * Double(2 + index % 2) + offset + .pi / 2
                dumpling.rotate(by: .radians(spin + 0.12 * sin(phase * 2 + offset)))
                let spriteScale = 0.94 + Double(index % 3) * 0.03
                dumpling.scaleBy(x: index.isMultiple(of: 3) ? -spriteScale : spriteScale, y: spriteScale)
                dumpling.draw(sprite, in: CGRect(x: -32, y: -32, width: 64, height: 64))
            }
            drawSteam(in: context, phase: phase * 2)
        }
    }

    private func drawContactShadow(in context: GraphicsContext) {
        context.drawLayer { shadow in
            shadow.addFilter(.blur(radius: 2))
            shadow.fill(ellipse(-22, -9, 46, 30), with: .color(Color(red: 0.21, green: 0.48, blue: 0.39).opacity(0.15)))
        }
    }

    private func drawBubbles(in context: GraphicsContext, phase: Double) {
        var water = context
        water.clip(to: ellipse(57, 60, 188, 188))
        for index in 0..<9 {
            let offset = Double(index) * .pi * 2 / 9
            let radius = 23 + Double(index % 3) * 26
            let x = 151 + cos(offset) * radius
            let y = 154 + sin(offset) * radius
            let pulse = (sin(phase * 2 + offset) + 1) / 2
            let bubbleRadius = 1.5 + pulse * 2.5
            water.stroke(ellipse(x - bubbleRadius, y - bubbleRadius, bubbleRadius * 2, bubbleRadius * 2), with: .color(.white.opacity(0.15 + pulse * 0.4)), lineWidth: 1.2)
        }
    }

    private func drawSteam(in context: GraphicsContext, phase: Double) {
        for index in 0..<3 {
            let cycle = (phase / (.pi * 2) * 2 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let x = 111 + Double(index) * 38 + 5 * sin(cycle * .pi * 2)
            let y = 60 - cycle * 30
            var steam = Path()
            steam.move(to: CGPoint(x: x, y: y))
            steam.addCurve(to: CGPoint(x: x + 2, y: y - 24), control1: CGPoint(x: x - 14, y: y - 9), control2: CGPoint(x: x + 14, y: y - 16))
            context.stroke(steam, with: .color(Color(red: 0.55, green: 0.66, blue: 0.43).opacity(sin(cycle * .pi) * 0.5)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
    }

    private func ellipse(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x, y: y, width: width, height: height))
    }
}
