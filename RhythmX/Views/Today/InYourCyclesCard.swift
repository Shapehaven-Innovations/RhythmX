//  InYourCyclesCard.swift
//  "In your cycles" on the Your energy and Possible today sheets: her own logs over her finished cycles, kept
//  apart from the typical curves above. Energy counts days per phase; Possible today shows each cycle a
//  symptom came up in. Below three finished cycles it says how many more are needed.

import SwiftUI

struct InYourCyclesCard: View {
    enum Content: Equatable {
        /// Days each tag was logged, by phase, with the hormone line for the current phase.
        case energy
        /// The cycles each of these symptoms was logged in during the current phase.
        case symptoms([TagPick])
    }

    let content: Content
    let history: CycleHistory
    let phase: Event.EventType
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("In your cycles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(DS.Color.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(history.hasEnough ? caption : "\(history.cycles.count) of \(CycleHistory.minimumCycles) cycles")
                    .font(.caption)
                    .foregroundColor(DS.Color.secondaryText)
                    .multilineTextAlignment(.trailing)
            }
            if history.hasEnough {
                switch content {
                case .energy:              energy
                case let .symptoms(picks): symptoms(picks)
                }
            } else {
                CyclesToGo(count: history.cycles.count)
                Text(neededText)
                    .font(.footnote)
                    .foregroundColor(DS.Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if content == .energy {
                if history.hasEnough {
                    Text(EnergyHistory.countNote)
                        .font(.caption)
                        .foregroundColor(DS.Color.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(EnergyHistory.hormoneLine(for: phase))
                    .font(.footnote)
                    .foregroundColor(DS.Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CardSurface(cornerRadius: 22))
    }

    private var caption: String {
        switch content {
        case .energy:   return "Days logged, last \(history.cycles.count) cycles"
        case .symptoms: return "Oldest to newest"
        }
    }

    private var neededText: String {
        let needed = history.cyclesNeeded == 1 ? "1 more finished cycle to go." : "\(history.cyclesNeeded) more finished cycles to go."
        switch content {
        case .energy:   return needed + " Then this shows your low and high energy days by phase."
        case .symptoms: return needed + " Then this shows how often these come up in your \(phase.rawValue) phase."
        }
    }

    // MARK: - Energy

    @ViewBuilder
    private var energy: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ForEach(EnergyHistory.picks) { pick in
                VStack(alignment: .leading, spacing: 4) {
                    Text(EnergyHistory.title(for: pick)).font(.subheadline.weight(.semibold))
                    ForEach(Event.EventType.allCases) { column in
                        Text("\(Self.shortName(column)): \(history.dayCount(for: pick, in: column))")
                            .font(.subheadline.weight(column == phase ? .bold : .regular))
                    }
                }
                .foregroundColor(DS.Color.primaryText)
                .accessibilityElement(children: .combine)
            }
        } else {
            VStack(spacing: 6) {
                HStack(alignment: .bottom, spacing: 6) {
                    Color.clear.frame(width: Self.labelWidth, height: 1)
                    ForEach(Event.EventType.allCases) { column in
                        Text(column == phase ? "\(Self.shortName(column))\n(now)" : Self.shortName(column))
                            .font(.caption2.weight(column == phase ? .bold : .regular))
                            .foregroundColor(column == phase ? DS.Color.primaryText : DS.Color.secondaryText)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .frame(minWidth: 0, maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                ForEach(EnergyHistory.picks) { pick in
                    let counts = Event.EventType.allCases.map { history.dayCount(for: pick, in: $0) }
                    HStack(spacing: 6) {
                        Text(EnergyHistory.title(for: pick))
                            .font(.footnote)
                            .foregroundColor(DS.Color.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: Self.labelWidth, alignment: .leading)
                        ForEach(Array(zip(Event.EventType.allCases, counts)), id: \.0) { column, count in
                            countCell(count, peak: counts.max() ?? 0, isNow: column == phase)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(EnergyHistory.title(for: pick)), days logged: " + zip(Event.EventType.allCases, counts)
                        .map { "\($0.rawValue) \($1)" }.joined(separator: ", "))
                }
            }
        }
    }

    private func countCell(_ count: Int, peak: Int, isNow: Bool) -> some View {
        let strength = peak == 0 ? 0 : Double(count) / Double(peak)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Text("\(count)")
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundColor(DS.Color.primaryText)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 32)
            .background(shape.fill(DS.Color.accent.opacity(0.06 + 0.24 * strength)))
            .overlay(shape.strokeBorder(DS.Color.primaryText.opacity(isNow ? 0.8 : 0), lineWidth: 1.5))
    }

    private static let labelWidth: CGFloat = 72

    static func shortName(_ phase: Event.EventType) -> String {
        phase == .menstrual ? "Period" : phase.rawValue.capitalized
    }

    // MARK: - Symptoms

    private func symptoms(_ picks: [TagPick]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(picks.enumerated()), id: \.element) { index, pick in
                let hits = history.hits(for: pick, in: phase)
                if index > 0 { Divider() }
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
                layout {
                    Image(systemName: TagGlyph.symbol(for: pick))
                        .font(.body)
                        .foregroundColor(DS.Color.accent)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pick.value)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(DS.Color.primaryText)
                        Text(CycleHistory.hitsText(hits))
                            .font(.caption)
                            .foregroundColor(DS.Color.secondaryText)
                    }
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    HStack(spacing: 4) {
                        ForEach(Array(hits.enumerated()), id: \.offset) { _, hit in
                            Image(systemName: hit ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 18))
                                .foregroundColor(hit ? DS.Color.accent : DS.Color.secondaryText)
                        }
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(pick.value), \(CycleHistory.hitsText(hits))")
            }
            Text("Logged in your \(phase.rawValue) phase."
                 + (picks.contains { $0.value == "Food Cravings" } ? " Food Cravings counts every craving tag." : ""))
                .font(.caption)
                .foregroundColor(DS.Color.secondaryText)
                .padding(.top, 4)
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
