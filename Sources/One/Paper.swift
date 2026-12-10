import SwiftUI

/// Paper: Bindle's look. Warm paper and ink by day, espresso and amber by night. Every colour lives here.
enum Paper {
    static let pane = Color(light: 0xFBF8F3, dark: 0x1B1714)
    static let card = Color(light: 0xF3EDE4, dark: 0x26201C)
    static let field = Color(light: 0xFFFFFF, dark: 0x29231F)
    static let selection = Color(light: 0xF0E1D2, dark: 0x3B2F1F)
    static let ink = Color(light: 0x2B2420, dark: 0xF3ECE3)
    static let onInk = Color(light: 0xFBF8F3, dark: 0x1B1714)
    static let accent = Color(light: 0xA94F27, dark: 0xF2B84B)
    static let line = Color(light: 0x2B2420, dark: 0xFFFFFF, alpha: 0.09)
    /// The rim of paper that floats over the page (the palette, a running copy). By day its shadow lifts it; by night
    /// shadows vanish into the dark, so a brighter rim does the lifting, like a macOS menu.
    static let rim = Color(light: 0x2B2420, dark: 0xFFFFFF, alpha: 0.09, darkAlpha: 0.16)
    /// The warm tint over the window's glass: chrome is glass, content is paper.
    static let glass = Color(light: 0xF1E9DD, dark: 0x2A231E, alpha: 0.74)
    static let amber = Color(red: 0.95, green: 0.72, blue: 0.29)

    /// A pastel wash for chips and shelves, in any hue.
    static func wash(_ hue: Double) -> Color { Color(hsl: hue, light: (0.70, 0.93), dark: (0.16, 0.16)) }

    /// Each folder keeps its own hue: the well-known ones by name, the rest by a stable hash of the name.
    static func hue(_ url: URL) -> Double {
        let known: [String: Double] = ["Desktop": 205, "Documents": 28, "Downloads": 140, "Applications": 265,
                                       "Pictures": 330, "Movies": 285, "Music": 350, "com~apple~CloudDocs": 200]
        if let hue = known[url.lastPathComponent] { return hue }
        let hues: [Double] = [28, 205, 140, 350, 265, 45, 175, 320]
        let n = url.lastPathComponent.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return hues[n % hues.count]
    }
}

extension Color {
    /// One colour for light mode and another for dark, following the window live.
    init(light: UInt32, dark: UInt32, alpha: Double = 1, darkAlpha: Double? = nil) {
        self.init(nsColor: NSColor(name: nil) { look in
            let isDark = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: isDark ? darkAlpha ?? alpha : alpha)
        })
    }

    /// A hue with its (saturation, lightness) for light and for dark mode, HSL as designers write it.
    init(hsl hue: Double, light: (Double, Double), dark: (Double, Double)) {
        self.init(nsColor: NSColor(name: nil) { look in
            let (s, l) = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            let v = l + s * min(l, 1 - l)
            return NSColor(hue: hue / 360, saturation: v == 0 ? 0 : 2 * (1 - l / v), brightness: v, alpha: 1)
        })
    }
}

extension Font {
    /// New York, for titles only. Everything else stays SF.
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .serif) }
}

/// System, Light or Dark, picked in the sidebar or the View menu.
enum Appearance: String, CaseIterable {
    case system = "Match System", light = "Light", dark = "Dark"
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

// MARK: The folder

/// The back of a folder with its tab, drawn in a 20×16 grid.
private struct FolderBack: Shape {
    func path(in r: CGRect) -> Path {
        let u = r.width / 20, v = r.height / 16
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * u, y: r.minY + y * v) }
        var path = Path()
        path.move(to: p(1, 14))
        path.addLine(to: p(1, 3))
        path.addQuadCurve(to: p(3, 1), control: p(1, 1))
        path.addLine(to: p(7.2, 1))
        path.addLine(to: p(9.2, 3))
        path.addLine(to: p(17, 3))
        path.addQuadCurve(to: p(19, 5), control: p(19, 3))
        path.addLine(to: p(19, 14))
        path.closeSubpath()
        return path
    }
}

/// Bindle's folder: a back, a sheet of paper and a front flap. `open` lifts the flap, for hover and for drops.
struct FolderIcon: View {
    let hue: Double
    var size: CGFloat = 20
    var open = false

    var body: some View {
        let u = size / 20
        let back = Color(hsl: hue, light: (0.48, 0.62), dark: (0.34, 0.42))
        let front = Color(hsl: hue, light: (0.70, 0.76), dark: (0.50, 0.58))
        ZStack {
            FolderBack().fill(back)
            RoundedRectangle(cornerRadius: u, style: .continuous)
                .fill(Color(light: 0xFFFFFF, dark: 0xEAE2D7))
                .frame(width: 14 * u, height: 6 * u)
                .position(x: 10 * u, y: (open ? 5.6 : 7) * u)
            RoundedRectangle(cornerRadius: 2 * u, style: .continuous)
                .fill(front)
                .overlay(alignment: .top) {   // a lit top edge, so the flap reads as a thing you can lift
                    Capsule().fill(.white.opacity(0.35)).frame(height: max(0.5, 0.45 * u)).padding(.horizontal, 2 * u).padding(.top, 0.4 * u)
                }
                .frame(width: 18 * u, height: 9.5 * u)
                .rotation3DEffect(.degrees(open ? -34 : 0), axis: (1, 0, 0), anchor: .bottom, perspective: 0.5)
                .position(x: 10 * u, y: 10.75 * u)
        }
        .frame(width: size, height: 16 * u)
        .animation(.spring(duration: 0.45, bounce: 0.08), value: open)
        .accessibilityHidden(true)
    }
}

/// The page's paper. With Translucent Background on it thins, so the desktop shows softly through.
struct PageBackground: View {
    @AppStorage("translucent") private var translucent = false
    var body: some View { Paper.pane.opacity(translucent ? 0.55 : 1) }
}

/// The window's frame: a breath of the accent drifting across its glass,
/// so the surround reads as one coloured surface the page rests on.
struct GlassFrame: View {
    var body: some View {
        LinearGradient(colors: [Paper.accent.opacity(0.10), .clear, Paper.accent.opacity(0.05)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

/// The warm tint over the window's glass (sidebar, inspector, the window's edge), thinner when translucent.
struct GlassTint: View {
    @AppStorage("translucent") private var translucent = false
    var body: some View { Paper.glass.opacity(translucent ? 0.3 : 1) }
}

extension View {
    /// Rows that scroll under a header or footer fade softly away instead of colliding with it (macOS 26 and later).
    @ViewBuilder func softEdges() -> some View {
        if #available(macOS 26, *) { scrollEdgeEffectStyle(.soft, for: .all) } else { self }
    }

    /// What floats above the page (the palette, toasts, a running copy) is Liquid Glass on macOS 26 and later,
    /// tinted with Bindle's paper so text keeps its contrast; on older systems it stays paper with a rim.
    @ViewBuilder func floatingGlass<S: InsettableShape>(_ shape: S, paper: Color = Paper.pane, tint: Double = 0.7,
                                                       interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            glassEffect(interactive ? .regular.tint(paper.opacity(tint)).interactive() : .regular.tint(paper.opacity(tint)), in: shape)
        } else {
            background(paper, in: shape).overlay(shape.strokeBorder(Paper.rim))
        }
    }
}

/// Bindle's motion, in one place. Calm, with no bounce: things arrive quickly and take their time to settle.
/// What you do hundreds of times a day (going into a folder, selecting, pressing, the palette) stays instant
/// or nearly; only the occasional and the decorative get the long, soft curves.
enum Motion {
    /// Ease-out with a long tail: arrivals, fades, things that appear.
    static func calm(_ duration: Double = 0.45) -> Animation { .timingCurve(0.22, 1, 0.36, 1, duration: duration) }
    /// Things that move on screen, list rows to new places, toasts: a critically damped spring, interruptible.
    static let settle = Animation.spring(duration: 0.5, bounce: 0)
    /// Hover: soft, short, never in the way.
    static let hover = Animation.spring(duration: 0.35, bounce: 0)
    /// Press feedback stays quick: the interface hears the click.
    static let press = Animation.easeOut(duration: 0.12)
}

/// The little bounce a folder does when something lands in it. Bump `trigger` to play it.
struct Gulp: ViewModifier {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, scale in
            view.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            CubicKeyframe(1.16, duration: 0.14)
            SpringKeyframe(1, duration: 0.55, spring: .init(duration: 0.55, bounce: 0.2))
        }
    }
}

// MARK: The character

/// Bindle's face: the amber folder from the icon. Blinks now and then; stays still with Reduce Motion.
struct Mascot: View {
    enum Mood { case happy, calm, puzzled }
    var size: CGFloat = 26
    var mood = Mood.happy
    @State private var blink = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { ctx, box in
            let u = box.width / 40
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * u, y: y * u) }
            var body = Path()
            body.move(to: p(2, 6))
            body.addQuadCurve(to: p(6, 2), control: p(2, 2))
            body.addLine(to: p(16, 2))
            body.addLine(to: p(20, 6))
            body.addLine(to: p(34, 6))
            body.addQuadCurve(to: p(38, 10), control: p(38, 6))
            body.addLine(to: p(38, 28))
            body.addQuadCurve(to: p(34, 32), control: p(38, 32))
            body.addLine(to: p(6, 32))
            body.addQuadCurve(to: p(2, 28), control: p(2, 32))
            body.closeSubpath()
            ctx.fill(body, with: .color(Paper.amber))
            let eye = Color(red: 0.17, green: 0.14, blue: 0.13)
            let h = blink ? 0.6 * u : 4.4 * u
            for x in [14.0, 26.0] {
                ctx.fill(Path(ellipseIn: CGRect(x: (x - 2.2) * u, y: 18 * u - h / 2, width: 4.4 * u, height: h)), with: .color(eye))
            }
            var mouth = Path()
            mouth.move(to: p(16, 23))
            switch mood {
            case .happy: mouth.addQuadCurve(to: p(24, 23), control: p(20, 26))
            case .calm: mouth.addLine(to: p(24, 23))
            case .puzzled: mouth.addQuadCurve(to: p(24, 23.5), control: p(20, 21))
            }
            ctx.stroke(mouth, with: .color(eye), style: StrokeStyle(lineWidth: 1.6 * u, lineCap: .round))
        }
        .frame(width: size, height: size * 0.8)
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 3...6)))
                blink = true
                try? await Task.sleep(for: .milliseconds(110))
                blink = false
            }
        }
    }
}

/// Initials in a warm circle, for you in the sidebar.
struct Avatar: View {
    let name: String
    var size: CGFloat = 28

    private var initials: String { name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased() }

    var body: some View {
        Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(Paper.ink)
            .frame(width: size, height: size)
            .background(Color(hsl: 28, light: (0.70, 0.93), dark: (0.30, 0.27)), in: Circle())   // a wash, a step brighter by night so it holds against the glass
            .overlay(Circle().strokeBorder(Paper.line))
    }
}

/// The icon for any item: Bindle's own folder for folders, the Quick Look thumbnail for files.
struct ItemIcon: View {
    let url: URL
    let isFolder: Bool
    var size: CGFloat = 28
    var open = false

    var body: some View {
        if isFolder {
            FolderIcon(hue: Paper.hue(url), size: size, open: open).frame(width: size, height: size)
        } else {
            Thumb(url: url, side: size)
        }
    }
}
