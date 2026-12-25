//  AuraCard.swift
//  The translucent card over the Phase Aura, on the insight sheets and the learning cards, with its title, the
//  "cycles to go" bars and the text colour that stays readable on it.

import SwiftUI

extension DS.Color {
    /// Secondary text on the aura or a translucent card: stronger than the system's secondary label, which is too
    /// faint there.
    static var auraSecondaryText: Color {
        guard DS.Theme.current == .blush else { return secondaryText }
        return Color(UIColor { $0.userInterfaceStyle == .dark
            ? UIColor(red: 235 / 255, green: 235 / 255, blue: 245 / 255, alpha: 0.68)
            : UIColor(red: 60 / 255, green: 60 / 255, blue: 67 / 255, alpha: 0.82) })
    }
}

struct AuraCardSurface: View {
    static let radius: CGFloat = 26
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        ZStack {
            // The shadow falls outside only: under a translucent card it would show through.
            shape
                .shadow(color: CardSurface.shadow.opacity(isDark ? 0.6 : 0.8), radius: 14, y: 10)
                .overlay(shape.blendMode(.destinationOut))
                .compositingGroup()
            shape.fill(DS.Color.cardBackground.opacity(isDark ? 0.62 : 0.66))
            shape.strokeBorder(Color.white.opacity(isDark ? 0.12 : 0.9), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    func auraCard() -> some View {
        padding(.horizontal, 18)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AuraCardSurface())
    }
}

/// A card's title and the quiet line under it.
struct AuraCardTitle: View {
    let title: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundColor(DS.Color.primaryText)
                .accessibilityAddTraits(.isHeader)
            if let caption {
                Text(caption).font(.footnote).foregroundColor(DS.Color.auraSecondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Three bars, one filled per finished cycle, and how many more are needed.
struct CyclesNeeded: View {
    let count: Int
    /// "Then this shows ...".
    let then: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CyclesToGo(count: count)
            Text(CycleHistory.neededLine(finished: count, then: then))
                .font(.subheadline)
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Three bars, one filled per finished cycle.
struct CyclesToGo: View {
    let count: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<CycleHistory.minimumCycles, id: \.self) { index in
                Capsule()
                    .fill(index < count ? DS.Color.accent : .clear)
                    .overlay(Capsule().strokeBorder(DS.Color.accent, lineWidth: 1))
                    .frame(height: 7)
            }
        }
        .accessibilityHidden(true)
    }
}
