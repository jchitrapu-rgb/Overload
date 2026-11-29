import SwiftUI
import CoreText

/// The phone app's look on the wrist: Permanent Marker headlines, Chakra Petch labels,
/// cut-corner shapes and the day colors. Everything here is static, so it costs no battery.
enum WFonts {
    static func register() {
        for name in ["PermanentMarker-Regular", "ChakraPetch-SemiBold", "ChakraPetch-Bold", "ChakraPetch-BoldItalic"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}

extension Font {
    static func marker(_ size: CGFloat) -> Font { .custom("PermanentMarker-Regular", size: size) }
    static func chakra(_ size: CGFloat) -> Font { .custom("ChakraPetch-Bold", size: size) }
    static func chakraSemi(_ size: CGFloat) -> Font { .custom("ChakraPetch-SemiBold", size: size) }
    static func chakraItalic(_ size: CGFloat) -> Font { .custom("ChakraPetch-BoldItalic", size: size) }
}

extension View {
    /// The forward lean the web app gives its brush lettering.
    func brush() -> some View {
        transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.12, d: 1, tx: 0, ty: 0))
    }
}

struct WLogo: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.05))
                    p.addLine(to: CGPoint(x: w * 0.95, y: h * 0.92))
                    p.addLine(to: CGPoint(x: w * 0.71, y: h * 0.92))
                    p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.5))
                    p.addLine(to: CGPoint(x: w * 0.29, y: h * 0.92))
                    p.addLine(to: CGPoint(x: w * 0.05, y: h * 0.92))
                    p.closeSubpath()
                }
                .fill(.white)
                Path { p in
                    p.move(to: CGPoint(x: w * 0.5, y: h * 0.6))
                    p.addLine(to: CGPoint(x: w * 0.63, y: h * 0.88))
                    p.addLine(to: CGPoint(x: w * 0.37, y: h * 0.88))
                    p.closeSubpath()
                }
                .fill(Theme.red)
            }
        }
    }
}

/// Flat press feedback (no continuous animation).
struct WPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}
