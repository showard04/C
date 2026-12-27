import SwiftUI

enum CStyle {
    static let ink = Color(red: 0.08, green: 0.19, blue: 0.12)
    static let secondaryInk = Color(red: 0.25, green: 0.37, blue: 0.30)
    static let accent = Color(red: 0.65, green: 0.90, blue: 0.76)
    static let accentGlass = accent.opacity(0.62)
    static let accentDeep = Color(red: 0.37, green: 0.61, blue: 0.49)
    static let background = Color(red: 0.92, green: 0.97, blue: 0.94)
    /// Space reserved at the bottom of each screen for the floating tab bar.
    static let tabBarClearance: CGFloat = 92
}

// MARK: - Glass

private struct GlassPanel<S: InsettableShape>: ViewModifier {
    var shape: S
    var tint: Color?
    var interactive: Bool

    @available(iOS 26.0, *)
    private func glass() -> Glass {
        var style = Glass.regular
        if let tint { style = style.tint(tint) }
        if interactive { style = style.interactive() }
        return style
    }

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(glass(), in: shape)
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(.regularMaterial)
                        if let tint { shape.fill(tint) }
                    }
                }
                .overlay {
                    shape.strokeBorder(.white.opacity(0.7), lineWidth: 1)
                }
        }
    }
}

extension View {
    func cGlass(radius: CGFloat = 30, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassPanel(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive))
    }

    func cGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassPanel(shape: Capsule(), tint: tint, interactive: interactive))
    }

    /// Translucent pastel-green glass capsule used for primary buttons.
    func cAccentButton() -> some View {
        cGlassCapsule(tint: CStyle.accentGlass, interactive: true)
    }
}

// MARK: - Background

struct CBackground: View {
    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            ZStack {
                CStyle.background
                glow(Color(red: 0.50, green: 0.84, blue: 0.65), opacity: 0.85, size: 320, blur: 50)
                    .position(x: w - 70, y: 90)
                glow(Color(red: 0.72, green: 0.92, blue: 0.80), opacity: 0.9, size: 340, blur: 55)
                    .position(x: 40, y: h * 0.56)
                glow(Color(red: 0.56, green: 0.88, blue: 0.69), opacity: 0.85, size: 320, blur: 55)
                    .position(x: w - 90, y: h - 80)
                glow(Color(red: 0.83, green: 0.95, blue: 0.69), opacity: 0.8, size: 200, blur: 45)
                    .position(x: 130, y: 40)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func glow(_ color: Color, opacity: Double, size: CGFloat, blur: CGFloat) -> some View {
        Circle()
            .fill(color.opacity(opacity))
            .frame(width: size, height: size)
            .blur(radius: blur)
    }
}

// MARK: - Shared components

/// Small rounded-square app mark.
struct CLogo: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(CStyle.accent)
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.8), lineWidth: 1)
            }
            .frame(width: 40, height: 40)
            .overlay {
                Text("C")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(CStyle.ink)
            }
            .accessibilityHidden(true)
    }
}

/// Flat pastel-green rounded tile with an SF Symbol (no gloss).
struct CIconTile: View {
    let systemName: String
    var size: CGFloat = 52
    var iconSize: CGFloat? = nil

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
            .fill(CStyle.accent)
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.31, style: .continuous)
                    .strokeBorder(.white.opacity(0.7), lineWidth: 1)
            }
            .shadow(color: Color(red: 0.18, green: 0.59, blue: 0.39).opacity(0.16), radius: 6, y: 4)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: systemName)
                    .font(.system(size: iconSize ?? size * 0.46, weight: .regular))
                    .foregroundStyle(CStyle.ink)
            }
            .accessibilityHidden(true)
    }
}

/// Small uppercase label with a glowing green dot.
struct CEyebrow: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color(red: 0.25, green: 0.75, blue: 0.50))
                .frame(width: 8, height: 8)
                .shadow(color: Color(red: 0.25, green: 0.75, blue: 0.50).opacity(0.8), radius: 4)
            Text(text.uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(1)
                .foregroundStyle(CStyle.secondaryInk)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Thin progress bar with a green fill.
struct CProgressBar: View {
    var fraction: Double

    var body: some View {
        Capsule()
            .fill(CStyle.ink.opacity(0.08))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(LinearGradient(
                            colors: [Color(red: 0.44, green: 0.82, blue: 0.60), CStyle.accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(width: geometry.size.width * max(0, min(1, fraction)))
                }
            }
            .accessibilityHidden(true)
    }
}

/// Four rounded viewfinder corners, drawn inset from the edges of the view.
struct CViewfinderCorners: Shape {
    var inset: CGFloat = 22
    var length: CGFloat = 26
    var radius: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        var p = Path()

        p.move(to: CGPoint(x: r.minX, y: r.minY + length))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + length, y: r.minY))

        p.move(to: CGPoint(x: r.maxX - length, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + radius), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + length))

        p.move(to: CGPoint(x: r.maxX, y: r.maxY - length))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.maxX - radius, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - length, y: r.maxY))

        p.move(to: CGPoint(x: r.minX + length, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - radius), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - length))

        return p
    }
}

/// Empty placeholder tile used behind empty states.
struct CGhostTile: View {
    var tint: Color
    var height: CGFloat
    var barWidth: CGFloat = 60
    var showsAvatar = true

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 8) {
                    if showsAvatar {
                        Circle()
                            .fill(.white.opacity(0.75))
                            .frame(width: 28, height: 28)
                    }
                    Capsule()
                        .fill(.white.opacity(0.7))
                        .frame(width: barWidth, height: 8)
                }
                .padding(14)
            }
            .cGlass(radius: 24, tint: tint)
            .accessibilityHidden(true)
    }
}
