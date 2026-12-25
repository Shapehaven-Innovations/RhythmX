//  FlowInsightViews.swift
//  "What your flow says": the one-line card on the insight sheets, the fuller card in Insights with a bar per
//  finished cycle, and the screen both open. On that screen the main care signs always show, in a plain card
//  under the topics; the full list is one tap away. Cycle and Planning only.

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

/// One line on the Your energy and Possible today sheets.
struct FlowSummaryCard: View {
    let insights: FlowInsights
    @State private var showDetail = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button { showDetail = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "drop")
                    .foregroundColor(DS.Color.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        Text(FlowGuideContent.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(DS.Color.primaryText)
                        if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                        if !insights.worthALook.isEmpty { WorthALookBadge() }
                    }
                    Text(insights.summary)
                        .font(.footnote)
                        .foregroundColor(DS.Color.primaryText)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(DS.Color.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CardSurface(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens your flow facts and the guide")
        .sheet(isPresented: $showDetail) { FlowDetailView(insights: insights) }
    }
}

/// The card in Insights: a sentence, then one bar per finished cycle.
struct FlowInsightCard: View {
    let insights: FlowInsights
    @State private var showDetail = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(FlowGuideContent.title)
                    .font(DS.Font.sectionHeader)
                    .foregroundColor(DS.Color.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(insights.longSummary)
                    .font(DS.Font.label)
                    .foregroundColor(DS.Color.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if insights.hasEnough {
                FlowCycleBars(cycles: insights.cycles)
                Text("Each bar runs from one period start to the next.")
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.secondaryText)
            } else {
                CyclesToGo(count: insights.cycles.count)
                Text("\(insights.cycles.count) of \(CycleHistory.minimumCycles) finished cycles. \(FlowGuideContent.howCounted)")
                    .font(DS.Font.caption)
                    .foregroundColor(DS.Color.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !insights.worthALook.isEmpty {
                Label {
                    Text("**Worth a look:** \(insights.worthALook.map { FlowGuideContent.entry(for: $0).title }.joined(separator: ", "))")
                } icon: {
                    Image(systemName: "eye").foregroundColor(DS.Color.accent)
                }
                .font(DS.Font.caption)
                .foregroundColor(DS.Color.primaryText)
            }
            Divider()
            Button { showDetail = true } label: {
                HStack {
                    Text(insights.worthALook.isEmpty ? "Read the flow guide" : "See what this can mean")
                        .font(DS.Font.label.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right").font(DS.Font.caption).accessibilityHidden(true)
                }
                .foregroundColor(DS.Color.accent)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .cardStyle()
        .sheet(isPresented: $showDetail) { FlowDetailView(insights: insights) }
    }
}

private struct FlowCycleBars: View {
    let cycles: [FlowInsights.Cycle]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let longest = Double(max(cycles.map(\.length).max() ?? 1, 1))
        VStack(alignment: .leading, spacing: 10) {
            ForEach(cycles) { cycle in
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
                layout {
                    Text(cycle.start, format: .dateTime.month(.abbreviated).day())
                        .font(DS.Font.caption)
                        .foregroundColor(DS.Color.secondaryText)
                        .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 52, alignment: .leading)
                        .padding(.top, 5)
                    VStack(alignment: .leading, spacing: 3) {
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(DS.Color.accent.opacity(0.28))
                                .frame(width: geo.size.width * Double(cycle.length) / longest)
                        }
                        .overlay(alignment: .leading) {
                            Text("\(cycle.length) days")
                                .font(DS.Font.caption.weight(.semibold))
                                .foregroundColor(DS.Color.primaryText)
                                .padding(.leading, 10)
                        }
                        .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 48 : 28)
                        if let flow = FlowInsights.flowText(cycle) {
                            Text(flow).font(DS.Font.caption).foregroundColor(DS.Color.secondaryText)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Detail

struct FlowDetailView: View {
    let insights: FlowInsights
    @State private var open: Set<FlowInsights.Topic>
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The first topic worth a look starts open.
    init(insights: FlowInsights, open: Set<FlowInsights.Topic>? = nil) {
        self.insights = insights
        _open = State(initialValue: open ?? Set(insights.worthALook.prefix(1)))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    facts.cardStyle()
                    topics
                    FlowHelpCard().cardStyle()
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
                fact("drop.fill", "Heavy in \(insights.heavyCycles) of \(count)", daysText(insights.heavyDays, "Heavy"), [.heavy])
                Divider()
                fact("drop", "Light in \(insights.lightCycles) of \(count)", daysText(insights.lightDays, "Light"), [.light])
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
