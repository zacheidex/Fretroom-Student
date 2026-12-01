import SwiftUI

extension EnvironmentValues {
    @Entry var studioLanguage: AppLanguage = .english
}

enum Ink {
    static let paper = Color(red: 0.965, green: 0.958, blue: 0.928)
    static let card = Color(red: 0.993, green: 0.986, blue: 0.959)
    static let main = Color(red: 0.116, green: 0.171, blue: 0.144)
    static let forest = Color(red: 0.125, green: 0.262, blue: 0.202)
    static let muted = Color(red: 0.351, green: 0.388, blue: 0.337)
    static let line = Color(red: 0.831, green: 0.838, blue: 0.780)
    static let sage = Color(red: 0.862, green: 0.897, blue: 0.826)
    static let gold = Color(red: 0.918, green: 0.782, blue: 0.535)
    static let sand = Color(red: 0.947, green: 0.874, blue: 0.729)
    static let clay = Color(red: 0.551, green: 0.284, blue: 0.170)
}

extension Font {
    static func editorial(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .serif) }
    static func meter(_ size: CGFloat) -> Font { .system(size: size, weight: .medium, design: .monospaced) }
}

struct Kicker: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(1.6)
    }
}

struct PickMark: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 40, y: size.height / 40)
            var pick = Path()
            pick.move(to: CGPoint(x: 20, y: 2))
            pick.addCurve(to: CGPoint(x: 36, y: 12), control1: CGPoint(x: 30, y: 2), control2: CGPoint(x: 37, y: 5))
            pick.addCurve(to: CGPoint(x: 21, y: 38), control1: CGPoint(x: 36, y: 20), control2: CGPoint(x: 26, y: 35))
            pick.addQuadCurve(to: CGPoint(x: 17, y: 37), control: CGPoint(x: 19, y: 40))
            pick.addCurve(to: CGPoint(x: 4, y: 12), control1: CGPoint(x: 11, y: 32), control2: CGPoint(x: 3, y: 19))
            pick.addCurve(to: CGPoint(x: 20, y: 2), control1: CGPoint(x: 3, y: 5), control2: CGPoint(x: 10, y: 2))
            context.fill(pick, with: .color(Ink.forest))
            for (i, height) in [9.0, 16.0, 10.0].enumerated() {
                let x = CGFloat(14 + i * 6)
                var line = Path()
                line.move(to: CGPoint(x: x, y: 17 - height / 2))
                line.addLine(to: CGPoint(x: x, y: 17 + height / 2))
                context.stroke(line, with: .color(Ink.paper), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
        }.accessibilityHidden(true)
    }
}

struct Brand: View {
    var body: some View {
        HStack(spacing: 6) {
            PickMark().frame(width: 31, height: 32)
            Text(verbatim: "Fretroom").font(.editorial(29)).tracking(-1.5)
        }.foregroundStyle(Ink.main).accessibilityElement(children: .combine)
    }
}

struct RoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                .frame(width: 40, height: 40).background(Ink.card, in: Circle())
                .overlay(Circle().strokeBorder(Ink.line))
        }.buttonStyle(.plain).foregroundStyle(Ink.main).accessibilityLabel(label)
    }
}

struct StudioButton: View {
    let title: String
    var icon: String? = nil
    var filled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)) }
                Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            }.padding(.horizontal, 14).frame(maxWidth: .infinity).frame(minHeight: 47)
                .background(filled ? Ink.forest : Ink.card, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(filled ? Ink.forest : Ink.line))
        }.buttonStyle(.plain).foregroundStyle(filled ? Ink.card : Ink.forest)
    }
}

struct Panel<Content: View>: View {
    var tint = Ink.card
    var padding: CGFloat = 17
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(tint, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Ink.line.opacity(0.8)))
    }
}

struct SectionTitle: View {
    let title: String
    var link: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.editorial(25)).tracking(-0.7)
            Spacer(minLength: 8)
            if let link, let action {
                Button(action: action) {
                    HStack(spacing: 5) {
                        Text(link).font(.caption.weight(.semibold))
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .medium))
                    }
                }.buttonStyle(.plain).foregroundStyle(Ink.forest)
            }
        }
    }
}

struct SheetHeader: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studioLanguage) private var l
    let section: String
    var body: some View {
        HStack {
            HStack(spacing: 8) {
                PickMark().frame(width: 21, height: 24)
                Kicker(text: section).foregroundStyle(Ink.muted)
            }
            Spacer()
            RoundButton(symbol: "xmark", label: l("Close", "关闭", "닫기")) { dismiss() }
                .accessibilityIdentifier("closeSheet")
        }
    }
}

struct SheetCanvas<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) { content }
                .frame(maxWidth: 630).padding(.horizontal, 23).padding(.top, 23).padding(.bottom, 36)
                .frame(maxWidth: .infinity)
        }
        .background(Ink.paper.ignoresSafeArea())
        .foregroundStyle(Ink.main)
        #if os(macOS)
        .frame(minWidth: 500, idealWidth: 580, minHeight: 460, idealHeight: 690)
        #endif
    }
}

struct FretTile: View {
    let family: Family
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let tints: (Color, Color)
            switch family {
            case .warmup: tints = (Ink.sand, Ink.clay)
            case .scales: tints = (Ink.sage, Ink.forest)
            case .picking: tints = (Color(red: 0.90, green: 0.78, blue: 0.69), Ink.clay)
            case .personal: tints = (Color(red: 0.83, green: 0.85, blue: 0.86), Ink.forest)
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(tints.0))
            context.translateBy(x: w * 0.52, y: h * 0.5)
            context.rotate(by: .degrees(-22))
            let dx = w / 4.3, dy = h / 10
            var grid = Path()
            for i in -4...4 {
                let x = CGFloat(i) * dx
                grid.move(to: CGPoint(x: x, y: -2.5 * dy))
                grid.addLine(to: CGPoint(x: x, y: 2.5 * dy))
            }
            for i in 0..<6 {
                let y = (CGFloat(i) - 2.5) * dy
                grid.move(to: CGPoint(x: -w, y: y))
                grid.addLine(to: CGPoint(x: w, y: y))
            }
            context.stroke(grid, with: .color(tints.1.opacity(0.68)), lineWidth: 0.85)
            let dots = family == .scales ? [(-1.5, 1.5), (-0.5, 0.5), (0.5, -0.5), (1.5, -1.5)] : [(-1.5, -0.5), (-0.5, 1.5), (0.5, -1.5)]
            for (x, y) in dots {
                let r = max(2.4, dy * 0.45)
                context.fill(Path(ellipseIn: CGRect(x: dx * x - r, y: dy * y - r, width: r * 2, height: r * 2)), with: .color(tints.1))
            }
        }.clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
    }
}

struct InstrumentDrawing: View {
    enum Kind { case tuner, tempo }
    let kind: Kind
    var body: some View {
        Canvas { context, size in draw(context, size) }.accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        var c = context
        c.scaleBy(x: size.width / 82, y: size.height / 54)
        let ink = kind == .tuner ? Ink.forest : Ink.clay
        func line(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat = 1) {
            var p = Path(); p.move(to: a); p.addLine(to: b)
            c.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        if kind == .tuner {
            let origin = CGPoint(x: 41, y: 51)
            var arc = Path()
            arc.addArc(center: origin, radius: 36, startAngle: .degrees(205), endAngle: .degrees(335), clockwise: false)
            c.stroke(arc, with: .color(ink.opacity(0.55)), lineWidth: 1)
            for i in 0...14 {
                let theta = (205 + Double(i) * 130 / 14) * Double.pi / 180
                let inner: Double = i.isMultiple(of: 2) ? 28 : 32
                let dx = cos(theta), dy = sin(theta)
                let inside = CGPoint(x: 41.0 + dx * inner, y: 51.0 + dy * inner)
                let outside = CGPoint(x: 41.0 + dx * 37.0, y: 51.0 + dy * 37.0)
                line(inside, outside, i == 7 ? 1.6 : 0.8)
            }
            line(origin, CGPoint(x: 51, y: 18), 2)
            c.fill(Path(ellipseIn: CGRect(x: 38, y: 48, width: 6, height: 6)), with: .color(ink))
        } else {
            var shape = Path()
            shape.move(to: CGPoint(x: 22, y: 49)); shape.addLine(to: CGPoint(x: 35, y: 7))
            shape.addQuadCurve(to: CGPoint(x: 43, y: 7), control: CGPoint(x: 39, y: 3))
            shape.addLine(to: CGPoint(x: 56, y: 49)); shape.closeSubpath()
            c.fill(shape, with: .color(ink.opacity(0.09)))
            c.stroke(shape, with: .color(ink), lineWidth: 1.4)
            for k in 0..<5 { line(CGPoint(x: 36, y: 16 + k * 4), CGPoint(x: 42, y: 16 + k * 4), 0.75) }
            line(CGPoint(x: 39, y: 44), CGPoint(x: 59, y: 13), 1.9)
            line(CGPoint(x: 50, y: 24), CGPoint(x: 54, y: 27), 4)
            line(CGPoint(x: 22, y: 45), CGPoint(x: 55, y: 45))
        }
    }
}
