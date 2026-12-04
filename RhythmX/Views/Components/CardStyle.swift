//  CardStyle.swift

import SwiftUI

/// The card every screen uses: the theme's card colour with a little depth over the living background,
/// a hairline highlight along the top edge and a soft shadow tinted with the theme (black at night).
struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardSurface(cornerRadius: DS.Radius.card))
    }
}

/// The card surface on its own, for tiles and other shapes that set their own padding and size.
struct CardSurface: View {
    var cornerRadius: CGFloat = DS.Radius.card
    var fill: Color = DS.Color.cardBackground

    /// White hairline: strong on light cards, a faint glint on dark ones.
    static let highlight = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 1, alpha: 0.10) : UIColor(white: 1, alpha: 0.75) })

    /// Light: a plum-tinted shadow (the design's 60, 20, 50 at 10%), dark: black at 35%.
    static let shadow = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(white: 0, alpha: 0.35) : UIColor(red: 60 / 255, green: 20 / 255, blue: 50 / 255, alpha: 0.12) })

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape
            .fill(fill)
            .overlay(
                shape.strokeBorder(LinearGradient(colors: [Self.highlight, Self.highlight.opacity(0)],
                                                  startPoint: .top, endPoint: .center), lineWidth: 1)
            )
            .shadow(color: Self.shadow, radius: 14, x: 0, y: 8)
    }
}

extension View {
    func cardStyle() -> some View { modifier(CardStyle()) }
}

// MARK: - Liquid Glass compatibility (iOS 26 look, iOS 17+ fallback)

extension View {
    /// Liquid Glass on iOS 26; a thin material in the same shape before that.
    @ViewBuilder
    func rhythmGlass<S: Shape>(interactive: Bool = false, in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                glassEffect(.regular.interactive(), in: shape)
            } else {
                glassEffect(.regular, in: shape)
            }
        } else {
            background(.ultraThinMaterial, in: shape)
        }
    }

    /// The glass button style on iOS 26; the bordered style before that.
    @ViewBuilder
    func rhythmGlassButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }

    /// The prominent glass button style on iOS 26; the prominent bordered style before that.
    @ViewBuilder
    func rhythmGlassProminentButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - iOS 18 effects with iOS 17 fallbacks

extension View {
    /// The "breathe" symbol effect on iOS 18; a pulse before that.
    @ViewBuilder
    func rhythmBreatheSymbol(isActive: Bool) -> some View {
        if #available(iOS 18.0, *) {
            symbolEffect(.breathe, isActive: isActive)
        } else {
            symbolEffect(.pulse, isActive: isActive)
        }
    }

    /// The zoom transition into a presented view on iOS 18; the normal presentation before that.
    @ViewBuilder
    func rhythmZoomTransition<ID: Hashable>(sourceID: ID, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }

    /// The source of that zoom transition on iOS 18; unchanged before that.
    @ViewBuilder
    func rhythmZoomSource<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

extension Color {
    /// `Color.mix(with:by:)` on iOS 18; a straight RGB blend before that.
    func rhythmMix(with other: Color, by fraction: Double) -> Color {
        if #available(iOS 18.0, *) {
            return mix(with: other, by: fraction)
        }
        var a: (r: CGFloat, g: CGFloat, b: CGFloat, o: CGFloat) = (0, 0, 0, 0)
        var b: (r: CGFloat, g: CGFloat, b: CGFloat, o: CGFloat) = (0, 0, 0, 0)
        UIColor(self).getRed(&a.r, green: &a.g, blue: &a.b, alpha: &a.o)
        UIColor(other).getRed(&b.r, green: &b.g, blue: &b.b, alpha: &b.o)
        let t = CGFloat(min(max(fraction, 0), 1))
        return Color(.sRGB,
                     red: Double(a.r + (b.r - a.r) * t), green: Double(a.g + (b.g - a.g) * t),
                     blue: Double(a.b + (b.b - a.b) * t), opacity: Double(a.o + (b.o - a.o) * t))
    }
}
