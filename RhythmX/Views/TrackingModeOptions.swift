//  TrackingModeOptions.swift
//  The choice between Cycle, Planning and Menopause, one row each with what it is for. Onboarding shows the rows
//  as separate cards, Settings as plain rows inside its "What you track" card.

import SwiftUI

struct TrackingModeOptions: View {
    enum Style { case cards, rows }

    /// Nil when nothing is picked yet (onboarding, first run).
    let selection: TrackingMode?
    let style: Style
    let onSelect: (TrackingMode) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: style == .cards ? 10 : 0) {
            ForEach(TrackingMode.allCases) { candidate in
                if style == .rows, candidate != TrackingMode.allCases.first { Divider() }
                option(candidate)
            }
        }
    }

    private func option(_ candidate: TrackingMode) -> some View {
        let selected = candidate == selection
        return Button {
            if reduceMotion { onSelect(candidate) } else { withAnimation(.spring(duration: 0.3)) { onSelect(candidate) } }
        } label: {
            switch style {
            case .cards:
                row(candidate, selected: selected)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(CardSurface(cornerRadius: 26))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(DS.Color.accent, lineWidth: selected ? 2 : 0))
            case .rows:
                row(candidate, selected: selected)
                    .padding(.vertical, 10)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func row(_ candidate: TrackingMode, selected: Bool) -> some View {
        HStack(spacing: 14) {
            // The icon is decoration: at accessibility sizes the words get its room.
            if !dynamicTypeSize.isAccessibilitySize {
                icon(candidate)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(DS.Color.accent.opacity(0.12)))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(candidate.title).font(.headline).foregroundColor(DS.Color.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(candidate.subtitle).font(.subheadline).foregroundColor(DS.Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            ZStack {
                Circle().strokeBorder(DS.Color.separator, lineWidth: 1.8).opacity(selected ? 0 : 1)
                if selected {
                    Circle().fill(DS.Color.accent)
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundColor(DS.Color.onAccent)
                }
            }
            .frame(width: 26, height: 26)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    @ViewBuilder
    private func icon(_ mode: TrackingMode) -> some View {
        switch mode {
        case .cycle:
            ZStack {
                ForEach(Array(Event.EventType.allCases.enumerated()), id: \.offset) { i, phase in
                    Circle()
                        .trim(from: Double(i) / 4 + 0.02, to: Double(i + 1) / 4 - 0.02)
                        .stroke(phase.defaultPhaseColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: 26, height: 26)
        case .planning:
            Image(systemName: "testtube.2").font(.title3).foregroundColor(DS.Color.accent)
        case .menopause:
            Image(systemName: "flame").font(.title3).foregroundColor(DS.Color.accent)
        }
    }
}

#Preview {
    struct Demo: View {
        @State private var mode: TrackingMode?
        var body: some View {
            TrackingModeOptions(selection: mode, style: .cards) { mode = $0 }.padding()
        }
    }
    return Demo()
}
