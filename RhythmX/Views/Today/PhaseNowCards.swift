//  PhaseNowCards.swift
//  "Your phase now" on Today (Cycle and Planning): cards to swipe through, from `PhaseNow`. At accessibility text
//  sizes they stack.

import SwiftUI

struct PhaseNowCards: View {
    let cards: [PhaseNow.Card]
    let onOpen: (PhaseNow.Destination) -> Void

    @State private var current: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your phase now")
                .font(.title2.weight(.semibold))
                .foregroundColor(DS.Color.primaryText)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, DS.Spacing.md)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 10) { ForEach(cards) { card($0) } }.padding(.horizontal, DS.Spacing.md)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(cards) { item in
                            card(item).containerRelativeFrame(.horizontal) { width, _ in min(width - 40, 316) }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $current)
                .contentMargins(.horizontal, DS.Spacing.md, for: .scrollContent)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                HStack(spacing: 7) {
                    ForEach(cards) { item in
                        Circle()
                            .fill(DS.Color.accent.opacity(item.id == (current ?? cards.first?.id) ? 1 : 0.28))
                            .frame(width: 7, height: 7)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
                .accessibilityHidden(true)
            }
        }
    }

    private func card(_ item: PhaseNow.Card) -> some View {
        Button { onOpen(item.destination) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    MoonPhaseView(phase: item.phase.moonPhase, color: item.phase.defaultPhaseColor, size: 28).frame(width: 30, height: 30)
                    Text(item.eyebrow).font(.footnote.weight(.semibold)).foregroundColor(DS.Color.auraSecondaryText)
                }
                Text(item.text)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(item.link).font(.subheadline.weight(.semibold)).foregroundColor(DS.Color.accent)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 136)
            .frame(maxHeight: .infinity, alignment: .top)
            .auraCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
