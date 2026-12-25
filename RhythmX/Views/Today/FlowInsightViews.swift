//  FlowInsightViews.swift
//  "What your flow says": the screen the period card in Cycles opens (`PeriodSignsCard`). The main care signs always
//  show, in a plain card under the topics; the full list is one tap away. Cycle and Planning only.

import SwiftUI

/// "Worth a look": an outlined badge with a symbol, so it never depends on colour.
struct WorthALookBadge: View {
    var body: some View {
        Label("Worth a look", systemImage: "eye")
            .font(.caption.weight(.semibold))
            .foregroundColor(DS.Color.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay(Capsule().strokeBorder(DS.Color.accent, lineWidth: 1))
            .fixedSize()
    }
}

// MARK: - Detail

struct FlowDetailView: View {
    let insights: FlowInsights
    /// Opens at "When to get care".
    let startsAtCare: Bool
    @State private var open: Set<FlowInsights.Topic>
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let careID = "care"

    /// The first topic worth a look starts open.
    init(insights: FlowInsights, open: Set<FlowInsights.Topic>? = nil, startsAtCare: Bool = false) {
        self.insights = insights
        self.startsAtCare = startsAtCare
        _open = State(initialValue: open ?? Set(insights.worthALook.prefix(1)))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        facts.cardStyle()
                        topics
                        FlowHelpCard().cardStyle().id(Self.careID)
                        textCard(FlowGuideContent.cannotTellTitle, FlowGuideContent.cannotTell)
                        textCard(FlowGuideContent.appliesTitle, FlowGuideContent.applies)
                        Text(FlowGuideContent.footer)
                            .font(DS.Font.caption)
                            .foregroundColor(DS.Color.secondaryText)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(DS.Spacing.md)
                }
                .onAppear { if startsAtCare { proxy.scrollTo(Self.careID, anchor: .top) } }
            }
            .themedPage()
            .navigationTitle(FlowGuideContent.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(DS.Color.accent)
    }

    // MARK: Facts

    @ViewBuilder
    private var facts: some View {
        let count = insights.cycles.count
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if insights.hasEnough {
                header(count == 1 ? "From your last cycle" : "From your last \(count) cycles")
                fact("moon.fill", "Heavy in \(insights.heavyCycles) of \(count)", daysText(insights.heavyDays, "Heavy"), [.heavy])
                Divider()
                fact("moon", "Light in \(insights.lightCycles) of \(count)", daysText(insights.lightDays, "Light"), [.light])
                Divider()
                fact("calendar", insights.lengthText,
                     insights.mayHaveSkippedLogging ? insights.sentence(for: .long) : "From one period start to the next", [.long, .short])
                if let range = insights.range {
                    Divider()
                    fact("arrow.left.and.right", range == 1 ? "1 day apart" : "\(range) days apart",
                         insights.mayHaveSkippedLogging ? "Your shortest and longest cycles, without the long gap" : "Your shortest and longest cycles", [.irregular])
                }
                if insights.rangesDoNotApply { note(FlowGuideContent.rangesHeldBack) }
            } else {
                header("Not enough to go on yet")
                CyclesToGo(count: count)
                note("\(count) of \(CycleHistory.minimumCycles) finished cycles. The guide below is here any time.")
            }
            note(FlowGuideContent.howCounted)
        }
    }

    private func daysText(_ count: Int, _ level: String) -> String {
        switch count {
        case 0:  return "No days marked \(level)"
        case 1:  return "1 day you marked \(level)"
        default: return "\(count) days you marked \(level)"
        }
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(DS.Font.sectionHeader)
            .foregroundColor(DS.Color.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(DS.Font.caption)
            .foregroundColor(DS.Color.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func fact(_ symbol: String, _ title: String, _ detail: String, _ topics: Set<FlowInsights.Topic>) -> some View {
        AdaptiveRow {
            Image(systemName: symbol).foregroundColor(DS.Color.accent).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(DS.Font.label.weight(.semibold)).foregroundColor(DS.Color.primaryText)
                Text(detail).font(DS.Font.caption).foregroundColor(DS.Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } trailing: {
            if !topics.isDisjoint(with: insights.worthALook) { WorthALookBadge() }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Topics

    private var topics: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(FlowGuideContent.entries) { entry in
                if entry.topic != FlowGuideContent.entries.first?.topic { Divider() }
                let isOpen = open.contains(entry.topic)
                Button { toggle(entry.topic) } label: {
                    AdaptiveRow {
                        Text(entry.title).font(DS.Font.sectionHeader).foregroundColor(DS.Color.primaryText)
                    } trailing: {
                        HStack(spacing: DS.Spacing.sm) {
                            if insights.worthALook.contains(entry.topic) { WorthALookBadge() }
                            Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                                .font(DS.Font.caption)
                                .foregroundColor(DS.Color.secondaryText)
                                .accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                if isOpen { FlowEntryBody(entry: entry).padding(.bottom, DS.Spacing.md) }
            }
        }
        .cardStyle()
    }

    private func toggle(_ topic: FlowInsights.Topic) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            if open.remove(topic) == nil { open.insert(topic) }
        }
    }

    private func textCard(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            header(title)
            Text(text).font(DS.Font.label).foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cardStyle()
    }
}

/// Leading content and a badge on one line; the badge goes underneath at accessibility text sizes.
private struct AdaptiveRow<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) { leading }
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 10) {
                leading
                Spacer(minLength: 0)
                trailing
            }
        }
    }
}

private struct BulletList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").accessibilityHidden(true)
                    Text(item).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .font(DS.Font.label)
        .foregroundColor(DS.Color.primaryText)
    }
}

private struct SourceLinks: View {
    let sources: [FlowGuideSource]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sources) { source in
                Link(destination: source.url) {
                    HStack(spacing: DS.Spacing.sm) {
                        Text(source.title).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.right").accessibilityHidden(true)
                    }
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.accent)
                    .frame(minHeight: 44)
                }
            }
        }
    }
}

private struct FlowEntryBody: View {
    let entry: FlowGuideEntry

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            section("What is usual") { paragraph(entry.usual) }
            section("Common reasons") { paragraph(entry.reasons) }
            section("When to talk to a clinician") { BulletList(items: entry.clinician) }
            section("Get urgent care") {
                if let note = entry.urgentNote { paragraph(note) } else { BulletList(items: entry.urgent) }
            }
            section("Sources") { SourceLinks(sources: entry.sources) }
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(DS.Font.label).foregroundColor(DS.Color.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func section<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(DS.Font.label.weight(.bold))
                .foregroundColor(DS.Color.primaryText)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

/// "When to get care": the signs closest to flow always show; every sign, emergencies first, opens under them.
private struct FlowHelpCard: View {
    @State private var showAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            title(FlowGuideContent.helpTitle, font: DS.Font.sectionHeader)
            Text(FlowGuideContent.helpIntro)
                .font(DS.Font.label)
                .foregroundColor(DS.Color.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            BulletList(items: FlowGuideContent.helpMain)
            DisclosureGroup(isExpanded: $showAll) {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    ForEach(FlowGuideContent.help) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            title(group.title, font: DS.Font.label.weight(.bold))
                            BulletList(items: group.signs)
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        title("Sources", font: DS.Font.label.weight(.bold))
                        SourceLinks(sources: FlowGuideContent.helpSources)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, DS.Spacing.sm)
            } label: {
                Text(FlowGuideContent.helpAll)
                    .font(DS.Font.label.weight(.semibold))
                    .foregroundColor(DS.Color.accent)
                    .frame(minHeight: 44)
            }
            .tint(DS.Color.accent)
        }
    }

    private func title(_ text: String, font: Font) -> some View {
        Text(text).font(font).foregroundColor(DS.Color.primaryText).accessibilityAddTraits(.isHeader)
    }
}
