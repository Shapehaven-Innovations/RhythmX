//  DoctorReportPDFRenderer.swift
//
//  One page for the doctor: the last period, the cycle length range and average, a bar chart and a table of the
//  last cycles, and the most logged symptoms and medicines. Only what the person logged is counted. Name and date
//  of birth are arguments only; they are drawn
//  on the page and nowhere else. The page ends with "Tracking tool, not medical advice." Portrait is one
//  column; landscape is still one page, in two columns (statistics, symptoms and medicines on the left, the
//  cycle chart and table on the right). When the person keeps Skin or Sexual activity switched on and has logged
//  either, a second page carries those sections as plain text tables (no colour encoding, so it prints in
//  greyscale), with the same header and disclaimer.

import UIKit

struct DoctorReportPDFRenderer {
    static let disclaimer = "Tracking tool, not medical advice."
    static let sparseMessage = "Log a few more cycles to see cycle statistics here. The report needs at least two completed cycles."
    static let rangeNote = "Dashed lines: \(DoctorReport.shortCycleDays) and \(DoctorReport.longCycleDays) days, the usual range for "
        + "adults not using hormonal contraception (FIGO 2018)."
    static let tableNote = "Counts are days the person logged. A dash means nothing was logged, not that nothing happened. "
        + "Flow days, Heavy and Light cover cycle days 1 to \(FlowInsights.flowDays.upperBound) and are not the length of a period. Other bleeding lists cycle days with "
        + "Spotting, or with Flow after day \(FlowInsights.flowDays.upperBound). Pain is cramps, pelvic pain or back pain."
    /// Medicines listed by name, enough for the whole tag library; the rest are counted.
    static let medicineLimit = 7
    static let gapNote = " A cycle over \(FlowInsights.longGap) days can also mean a period was not logged, so the numbers at the top leave it out. "
        + "Bars stop at \(chartLimit) days."
    /// A longer bar is cut here with a break in it, so one long gap does not flatten the others.
    static let chartLimit = 100
    static let menopauseSparseMessage = "Log a few entries in Menopause mode to see them here."

    var today: Date = Date()
    var calendar: Calendar = .current

    init(today: Date = Date(), calendar: Calendar = .current) {
        self.today = today
        self.calendar = calendar
    }

    // MARK: - Cycle report

    /// A report built in Menopause mode renders its variant.
    func render(_ report: DoctorReport, paper: PaperSize, orientation: PaperSize.Orientation = .portrait,
                name: String?, birthDate: Date?) -> Data {
        if let menopause = report.menopause {
            return renderMenopause(menopause, paper: paper, orientation: orientation, name: name, birthDate: birthDate,
                                   sections: report)
        }
        let page = CGRect(origin: .zero, size: paper.size(orientation))
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: PDFDrawing.format(title: "Cycle Report"))
        return renderer.pdfData { context in
            context.beginPage()
            let cg = context.cgContext
            var y = header(cg, page: page, title: "Cycle Report", name: name, birthDate: birthDate)
            let margin = PDFDrawing.margin
            let width = page.width - 2 * margin

            if orientation == .landscape {
                landscapeColumns(cg, report: report, page: page, top: y)
                footer(cg, page: page)
                sectionsPage(context, report: report, page: page, title: "Cycle Report", name: name, birthDate: birthDate)
                return
            }

            if report.hasEnoughData {
                y = statTiles(cg, y: y, width: width, tiles: cycleTiles(report))
                y = sectionTitle("Cycle lengths, last \(report.cycleLengths.count)", y: y)
                y = cycleChart(cg, report: report, y: y + 12, width: width)
            } else {
                y = sectionTitle("Cycle statistics", y: y)
                y = note(Self.sparseMessage, y: y, width: width)
            }
            y = cycleTable(cg, report, x: margin, y: y, width: width)

            let gutter: CGFloat = 28
            let column = (width - gutter) / 2
            let bottom = max(symptomSection(cg, report, x: margin, y: y, width: column),
                             medicineSection(cg, report, x: margin + column + gutter, y: y, width: column))
            countsNote(report, x: margin, y: bottom, width: width)

            footer(cg, page: page)
            sectionsPage(context, report: report, page: page, title: "Cycle Report", name: name, birthDate: birthDate)
        }
    }

    // MARK: - Menopause variant

    /// - Parameter sections: the report whose Skin and Sexual activity sections go on a second page, if any.
    func renderMenopause(_ report: MenopauseReport, paper: PaperSize, orientation: PaperSize.Orientation = .portrait,
                         name: String?, birthDate: Date?, sections: DoctorReport? = nil) -> Data {
        let page = CGRect(origin: .zero, size: paper.size(orientation))
        let renderer = UIGraphicsPDFRenderer(bounds: page, format: PDFDrawing.format(title: "Menopause Report"))
        return renderer.pdfData { context in
            context.beginPage()
            let cg = context.cgContext
            var y = header(cg, page: page, title: "Menopause Report", name: name, birthDate: birthDate)
            let margin = PDFDrawing.margin
            let width = page.width - 2 * margin

            defer {
                if let sections {
                    sectionsPage(context, report: sections, page: page, title: "Menopause Report", name: name, birthDate: birthDate)
                }
            }
            guard report.hasData else {
                y = sectionTitle("Menopause tracking", y: y)
                _ = note(Self.menopauseSparseMessage, y: y, width: width)
                footer(cg, page: page)
                return
            }

            let last = report.lastPeriod.map { $0.formatted(.dateTime.year().month(.abbreviated).day()) } ?? "Not logged"
            y = statTiles(cg, y: y, width: width, tiles: [
                ("Months since last period", report.monthsText),
                ("Last period started", last),
                ("This week", "\(report.hotFlashesPerWeek.last ?? 0) hot flashes")
            ])

            let series: [(String, [Int])] = [
                ("Hot flashes", report.hotFlashesPerWeek),
                ("Night sweats", report.nightSweatsPerWeek),
                ("Poor sleep", report.poorSleepPerWeek)
            ]
            y = sectionTitle("Per week, last \(MenopauseInsights.weeks) weeks, oldest first", y: y)
            // A4 landscape is the shortest page: the charts give up height so the text under them keeps three lines.
            let textHeight: CGFloat = 18 + 36
            let room = page.maxY - PDFDrawing.margin - 24 - textHeight - y
            let chartHeight = min(54, room / CGFloat(series.count) - Self.weeklyChartLabels)
            for item in series {
                y = weeklyChart(cg, series: item, y: y, width: width, chartHeight: chartHeight)
            }
            let gutter: CGFloat = 28
            let column = (width - gutter) / 2
            _ = sectionTitle(report.lastPeriod == nil ? "Bleeding logged, last 12 months" : "Bleeding after the last period", y: y)
            PDFDrawing.paragraph(report.bleedingDays.isEmpty && report.lastPeriod == nil ? "No Flow or Spotting logged." : bleedingText(report.bleedingDays), in: CGRect(x: margin, y: y + 18, width: column, height: 26),
                                 font: PDFDrawing.font(9.5))
            if let medicines = report.medicines {
                let x = margin + column + gutter
                _ = sectionTitle("Medicines, days in \(MenopauseInsights.weeks) weeks", x: x, y: y)
                let more = medicines.count - Self.medicineLimit
                let text = medicines.isEmpty ? "None logged."
                    : medicines.prefix(Self.medicineLimit).map { "\($0.label) \($0.count)" }.joined(separator: ", ")
                        + (more > 0 ? ", and \(more) more" : "")
                PDFDrawing.paragraph(text, in: CGRect(x: x, y: y + 18, width: column, height: page.maxY - margin - 22 - y - 18),
                                     font: PDFDrawing.font(8.5))
            }

            footer(cg, page: page)
        }
    }

    /// "3 days: Jan 3, 2026, Jan 4, 2026": the latest four dates, oldest first.
    private func bleedingText(_ days: [Date]) -> String {
        guard !days.isEmpty else { return "No Flow or Spotting logged after day \(FlowInsights.flowDays.upperBound) of it." }
        let shown = days.suffix(4).map { $0.formatted(.dateTime.year().month(.abbreviated).day()) }.joined(separator: "; ")
        return "\(dayCount(days.count)) with Flow or Spotting\(days.count > 4 ? ", latest" : ""): \(shown)"
    }

    // MARK: - Skin and sexual activity

    static let skinTitle = "Skin"
    static let sexualActivityTitle = "Sexual activity"

    /// A second page, only when an included section has something logged.
    static func hasSectionsPage(_ report: DoctorReport) -> Bool {
        (report.skin?.hasData ?? false) || (report.sexualActivity?.hasData ?? false)
    }

    private func sectionsPage(_ context: UIGraphicsPDFRendererContext, report: DoctorReport, page: CGRect,
                              title: String, name: String?, birthDate: Date?) {
        guard Self.hasSectionsPage(report) else { return }
        context.beginPage()
        let cg = context.cgContext
        let margin = PDFDrawing.margin
        let width = page.width - 2 * margin
        var y = header(cg, page: page, title: title, name: name, birthDate: birthDate)
        if let skin = report.skin { y = skinSection(cg, skin, y: y, width: width) }
        if let sex = report.sexualActivity { y = sexualActivitySection(cg, sex, y: y, width: width) }
        footer(cg, page: page)
    }

    private func dayCount(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }

    private func list<T: RawRepresentable>(_ items: [T]) -> String where T.RawValue == String {
        guard let first = items.first else { return "-" }
        return ([first.rawValue] + items.dropFirst().map { $0.rawValue.lowercased() }).joined(separator: ", ")
    }

    private func phaseName(_ phase: Event.EventType) -> String { phase.rawValue.capitalized }

    private func skinSection(_ cg: CGContext, _ skin: SkinReport, y: CGFloat, width: CGFloat) -> CGFloat {
        let margin = PDFDrawing.margin
        var y = sectionTitle(Self.skinTitle, y: y)
        guard skin.hasData else { return note("No skin logged yet.", y: y, width: width) }

        let cycles = skin.cyclesCovered == 1 ? "1 cycle" : "\(skin.cyclesCovered) cycles"
        var summary = "\(dayCount(skin.loggedDays)) with a skin log, across \(cycles). Logged and Flared count days per area; "
            + "a flare day has any type other than Clear. A phase column shows flare days / days with a skin log in that phase."
        summary += skin.hasPhaseData
            ? " A percentage is shown once a phase has \(SkinStats.minimumDaysPerPhase) or more logged days."
            : " Percentages need skin logs in \(SkinStats.minimumCycles) cycles "
                + "(\(min(skin.cyclesCovered, SkinStats.minimumCycles)) of \(SkinStats.minimumCycles) so far), so counts are shown instead."
        y += PDFDrawing.paragraph(summary, in: CGRect(x: margin, y: y, width: width, height: 60),
                                  font: PDFDrawing.font(9.5), color: PDFDrawing.muted) + 10

        // Columns: area, days logged, flare days, types, colours, then one per phase. Counts and phases have fixed
        // widths; types and colours share what is left.
        let phases = Event.EventType.allCases
        let phaseWidth = max(60, width * 0.115)
        let fixedWidth: CGFloat = 52 + 42 + 34 + phaseWidth * CGFloat(phases.count)
        let rest = max(0, width - fixedWidth)
        let columns: [(String, CGFloat)] = [("Area", 52), ("Logged", 42), ("Flared", 34),
                                            ("Mostly", rest * 0.47), ("Colour", rest * 0.53)]
            + phases.map { (phaseName($0), phaseWidth) }
        let rowHeight: CGFloat = 15
        let headerFont = PDFDrawing.font(8.5, weight: .semibold)
        let cellFont = PDFDrawing.font(8.5)

        func drawRow(_ cells: [String], font: UIFont, color: UIColor = PDFDrawing.ink) {
            var x = margin
            for (index, cell) in cells.enumerated() {
                let columnWidth = columns[index].1
                PDFDrawing.text(cell, in: CGRect(x: x + 3, y: y + 2, width: columnWidth - 6, height: rowHeight - 2),
                                font: font, color: color)
                x += columnWidth
            }
            y += rowHeight
        }

        drawRow(columns.map(\.0), font: headerFont, color: PDFDrawing.muted)
        PDFDrawing.rule(cg, from: CGPoint(x: margin, y: y), to: CGPoint(x: margin + width, y: y))
        for (index, area) in skin.areas.enumerated() {
            if index % 2 == 1 {
                cg.setFillColor(PDFDrawing.faint.cgColor)
                cg.fill(CGRect(x: margin, y: y, width: width, height: rowHeight))
            }
            let phaseCells = area.phases.map { cell -> String in
                guard cell.loggedDays > 0 else { return "-" }
                let counts = "\(cell.flareDays)/\(cell.loggedDays)"
                return cell.percent.map { "\($0)% (\(counts))" } ?? counts
            }
            drawRow([area.area.rawValue, "\(area.loggedDays)", "\(area.flareDays)", list(area.topKinds), list(area.topColours)]
                    + phaseCells, font: cellFont)
        }
        return y + 18
    }

    private func sexualActivitySection(_ cg: CGContext, _ sex: SexualActivityReport, y: CGFloat, width: CGFloat) -> CGFloat {
        let margin = PDFDrawing.margin
        var y = sectionTitle(Self.sexualActivityTitle, y: y)
        guard sex.hasData else { return note("No sexual activity logged yet.", y: y, width: width) }

        var summary = "\(dayCount(sex.totalDays)) with sex logged. Sex and intercourse logged on the same day count as one day."
        if sex.painfulDays > 0 { summary += " Painful sex: \(dayCount(sex.painfulDays))." }
        if sex.spottingAfterDays > 0 { summary += " Spotting after sex: \(dayCount(sex.spottingAfterDays))." }
        y += PDFDrawing.paragraph(summary, in: CGRect(x: margin, y: y, width: width, height: 40),
                                  font: PDFDrawing.font(9.5), color: PDFDrawing.muted) + 8

        let rowHeight: CGFloat = 15
        let gutter: CGFloat = 28
        let tableWidth = min(220, (width - gutter) / 2)
        func table(x: CGFloat, heading: String, rows: [(String, String)]) -> CGFloat {
            var rowY = y
            PDFDrawing.text(heading, in: CGRect(x: x + 3, y: rowY + 2, width: tableWidth * 0.7, height: rowHeight - 2),
                            font: PDFDrawing.font(8.5, weight: .semibold), color: PDFDrawing.muted)
            PDFDrawing.text("Days", in: CGRect(x: x + tableWidth * 0.7, y: rowY + 2, width: tableWidth * 0.3 - 3, height: rowHeight - 2),
                            font: PDFDrawing.font(8.5, weight: .semibold), color: PDFDrawing.muted, alignment: .right)
            rowY += rowHeight
            PDFDrawing.rule(cg, from: CGPoint(x: x, y: rowY), to: CGPoint(x: x + tableWidth, y: rowY))
            for (index, row) in rows.enumerated() {
                if index % 2 == 1 {
                    cg.setFillColor(PDFDrawing.faint.cgColor)
                    cg.fill(CGRect(x: x, y: rowY, width: tableWidth, height: rowHeight))
                }
                PDFDrawing.text(row.0, in: CGRect(x: x + 3, y: rowY + 2, width: tableWidth * 0.7, height: rowHeight - 2),
                                font: PDFDrawing.font(9))
                PDFDrawing.text(row.1, in: CGRect(x: x + tableWidth * 0.7, y: rowY + 2, width: tableWidth * 0.3 - 3, height: rowHeight - 2),
                                font: PDFDrawing.font(9, weight: .semibold), alignment: .right)
                rowY += rowHeight
            }
            return rowY
        }

        var bottom = y
        var x = margin
        if !sex.perCycle.isEmpty {
            let rows = sex.perCycle.map { cycle -> (String, String) in
                let start = cycle.start.formatted(.dateTime.year().month(.abbreviated).day())
                return (cycle.isCurrent ? "\(start) (current)" : start, "\(cycle.days)")
            }
            bottom = max(bottom, table(x: x, heading: "Cycle starting", rows: rows))
            x += tableWidth + gutter
        }
        if sex.perPhase.contains(where: { $0.days > 0 }) {
            bottom = max(bottom, table(x: x, heading: "Phase", rows: sex.perPhase.map { (phaseName($0.phase), "\($0.days)") }))
        }
        return bottom + 18
    }

    // MARK: - Landscape

    /// Two columns under the header: statistics, symptoms and medicines on the left, the cycle chart and
    /// table on the right, with a thin rule between them.
    private func landscapeColumns(_ cg: CGContext, report: DoctorReport, page: CGRect, top: CGFloat) {
        let margin = PDFDrawing.margin
        let gutter: CGFloat = 28
        let columnWidth = (page.width - 2 * margin - gutter) / 2
        let left = margin
        let right = margin + columnWidth + gutter
        let bottom = page.maxY - margin - 28

        var leftY = top
        if report.hasEnoughData {
            leftY = statTiles(cg, x: left, y: leftY, width: columnWidth, tiles: cycleTiles(report))
        } else {
            leftY = sectionTitle("Cycle statistics", x: left, y: leftY)
            leftY = note(Self.sparseMessage, x: left, y: leftY, width: columnWidth)
        }
        leftY = symptomSection(cg, report, x: left, y: leftY, width: columnWidth)
        leftY = medicineSection(cg, report, x: left, y: leftY, width: columnWidth)
        countsNote(report, x: left, y: leftY, width: columnWidth)

        var rightY = top
        if report.hasEnoughData {
            rightY = sectionTitle("Cycle lengths, last \(report.cycleLengths.count)", x: right, y: rightY)
            rightY = cycleChart(cg, report: report, x: right, y: rightY + 12, width: columnWidth, chartHeight: 105)
        }
        rightY = cycleTable(cg, report, x: right, y: rightY, width: columnWidth)

        let divider = margin + columnWidth + gutter / 2
        PDFDrawing.rule(cg, from: CGPoint(x: divider, y: top), to: CGPoint(x: divider, y: min(max(leftY, rightY), bottom)))
    }

    // MARK: - Pieces

    private func cycleTiles(_ report: DoctorReport) -> [(String, String)] {
        let last = report.lastPeriodStart.map { $0.formatted(.dateTime.year().month(.abbreviated).day()) } ?? "-"
        let range: String
        switch (report.shortestCycle, report.longestCycle) {
        case let (low?, high?): range = low == high ? "\(low) days" : "\(low) to \(high) days"
        default:                range = "-"
        }
        return [("Last period started", last), ("Shortest to longest", range), ("Average cycle", days(report.averageCycle))]
    }

    private func symptomSection(_ cg: CGContext, _ report: DoctorReport, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        let y = sectionTitle("Most logged symptoms", x: x, y: y)
        return report.topSymptoms.isEmpty ? note("No symptom tags logged yet.", x: x, y: y, width: width)
            : symptomRows(cg, report.topSymptoms, x: x, y: y, width: width)
    }

    private func medicineSection(_ cg: CGContext, _ report: DoctorReport, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        guard let medicines = report.medicines else { return y }
        let y = sectionTitle("Medicines logged", x: x, y: y)
        return medicines.isEmpty ? note("None logged.", x: x, y: y, width: width)
            : symptomRows(cg, Array(medicines.prefix(Self.medicineLimit)), x: x, y: y, width: width)
    }

    private func countsNote(_ report: DoctorReport, x: CGFloat, y: CGFloat, width: CGFloat) {
        guard let since = report.countsSince, !(report.topSymptoms.isEmpty && (report.medicines ?? []).isEmpty) else { return }
        let more = (report.medicines ?? []).count - Self.medicineLimit
        PDFDrawing.text("Days logged since \(since.formatted(.dateTime.year().month(.abbreviated).day()))."
                            + (more > 0 ? " \(more) more medicine\(more == 1 ? " is" : "s are") not listed." : ""),
                        in: CGRect(x: x, y: y - 8, width: width, height: 12), font: PDFDrawing.font(8), color: PDFDrawing.muted)
    }

    /// One row per cycle, the running cycle last.
    private func cycleTable(_ cg: CGContext, _ report: DoctorReport, x left: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        var y = sectionTitle("Cycle by cycle", x: left, y: y)
        guard !report.cycles.isEmpty else { return note("No period logged yet.", x: left, y: y, width: width) }
        let columns: [(String, CGFloat)] = [("Period start", 0.19), ("Length", 0.115), ("Flow days", 0.13), ("Heavy", 0.11),
                                            ("Light", 0.10), ("Other bleeding", 0.255), ("Pain", 0.10)]
        let rowHeight: CGFloat = 15
        func draw(_ cells: [String], weight: UIFont.Weight = .regular, color: UIColor = PDFDrawing.ink) {
            var x = left
            for (cell, column) in zip(cells, columns) {
                PDFDrawing.text(cell, in: CGRect(x: x + 3, y: y + 2, width: column.1 * width - 4, height: rowHeight - 2),
                                font: PDFDrawing.font(8.5, weight: weight), color: color)
                x += column.1 * width
            }
            y += rowHeight
        }
        draw(columns.map(\.0), weight: .semibold, color: PDFDrawing.muted)
        PDFDrawing.rule(cg, from: CGPoint(x: left, y: y), to: CGPoint(x: left + width, y: y))
        for (index, cycle) in report.cycles.enumerated() {
            if index % 2 == 1 {
                cg.setFillColor(PDFDrawing.faint.cgColor)
                cg.fill(CGRect(x: left, y: y, width: width, height: rowHeight))
            }
            func count(_ value: Int) -> String { value == 0 ? "-" : "\(value)" }
            let runningDay = (calendar.dateComponents([.day], from: cycle.start, to: calendar.startOfDay(for: today)).day ?? 0) + 1
            draw([cycle.start.formatted(.dateTime.year().month(.abbreviated).day()), cycle.length.map(String.init) ?? "Day \(runningDay)",
                  count(cycle.flowDays), count(cycle.heavyDays), count(cycle.lightDays), dayList(cycle.otherBleeding), count(cycle.painDays)])
        }
        y += 4
        y += PDFDrawing.paragraph(Self.tableNote + (report.hasLongGap ? Self.gapNote : ""), in: CGRect(x: left, y: y, width: width, height: 52),
                                  font: PDFDrawing.font(8), color: PDFDrawing.muted)
        return y + 12
    }

    /// "day 14", "days 14, 15, 16 +2".
    private func dayList(_ days: [Int]) -> String {
        guard !days.isEmpty else { return "-" }
        let shown = days.prefix(3).map(String.init).joined(separator: ", ")
        return (days.count == 1 ? "day " : "days ") + shown + (days.count > 3 ? " +\(days.count - 3)" : "")
    }

    private func days(_ value: Double?) -> String {
        guard let value else { return "-" }
        let rounded = value.rounded()
        return abs(value - rounded) < 0.05 ? "\(Int(rounded)) days" : "\(value.formatted(.number.precision(.fractionLength(1)))) days"
    }

    /// Title, the app icon, the prepared date and the optional patient line. Returns the next free y.
    private func header(_ cg: CGContext, page: CGRect, title: String, name: String?, birthDate: Date?) -> CGFloat {
        let margin = PDFDrawing.margin
        let width = page.width - 2 * margin
        let logo: CGFloat = 30
        PDFDrawing.text(title, in: CGRect(x: margin, y: margin, width: width - logo - 12, height: 30),
                        font: PDFDrawing.font(22, weight: .bold))
        PDFDrawing.drawAppIcon(in: cg, rect: CGRect(x: page.maxX - margin - logo, y: margin - 2, width: logo, height: logo))
        PDFDrawing.text("Prepared \(today.formatted(.dateTime.year().month(.wide).day()))",
                        in: CGRect(x: margin, y: margin + 30, width: width - logo - 12, height: 14),
                        font: PDFDrawing.font(9.5), color: PDFDrawing.muted)
        var y = margin + 52

        var parts: [String] = []
        if let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty { parts.append("Name: \(name)") }
        if let birthDate { parts.append("Date of birth: \(birthDate.formatted(.dateTime.year().month(.abbreviated).day()))") }
        if !parts.isEmpty {
            PDFDrawing.text(parts.joined(separator: "      "), in: CGRect(x: margin, y: y, width: width, height: 16),
                            font: PDFDrawing.font(11, weight: .medium))
            y += 20
        }
        PDFDrawing.rule(cg, from: CGPoint(x: margin, y: y), to: CGPoint(x: page.maxX - margin, y: y))
        return y + 12
    }

    private func sectionTitle(_ title: String, x: CGFloat = PDFDrawing.margin, y: CGFloat) -> CGFloat {
        PDFDrawing.text(title, at: CGPoint(x: x, y: y), font: PDFDrawing.font(12, weight: .semibold))
        return y + 20
    }

    private func note(_ text: String, x: CGFloat = PDFDrawing.margin, y: CGFloat, width: CGFloat) -> CGFloat {
        let height = PDFDrawing.paragraph(text, in: CGRect(x: x, y: y, width: width, height: 60),
                                          font: PDFDrawing.font(10.5), color: PDFDrawing.muted)
        return y + height + 14
    }

    /// The tile value font, smaller when the text would not fit.
    private func fitted(_ text: String, width: CGFloat) -> UIFont {
        let sizes: [CGFloat] = [16, 15, 14, 13, 12]
        let fonts = sizes.map { PDFDrawing.font($0, weight: .semibold) }
        return fonts.first { text.size(withAttributes: [.font: $0]).width <= width } ?? PDFDrawing.font(11, weight: .semibold)
    }

    private func statTiles(_ cg: CGContext, x: CGFloat = PDFDrawing.margin, y: CGFloat, width: CGFloat,
                           tiles: [(String, String)]) -> CGFloat {
        let gap: CGFloat = 10
        let tileWidth = (width - gap * CGFloat(tiles.count - 1)) / CGFloat(tiles.count)
        let height: CGFloat = 54
        for (index, tile) in tiles.enumerated() {
            let frame = CGRect(x: x + CGFloat(index) * (tileWidth + gap), y: y, width: tileWidth, height: height)
            cg.setFillColor(PDFDrawing.faint.cgColor)
            cg.addPath(UIBezierPath(roundedRect: frame, cornerRadius: 8).cgPath)
            cg.fillPath()
            PDFDrawing.text(tile.0, in: CGRect(x: frame.minX + 10, y: frame.minY + 8, width: frame.width - 20, height: 13),
                            font: PDFDrawing.font(9), color: PDFDrawing.muted)
            PDFDrawing.text(tile.1, in: CGRect(x: frame.minX + 10, y: frame.minY + 24, width: frame.width - 20, height: 22),
                            font: fitted(tile.1, width: frame.width - 20))
        }
        return y + height + 18
    }

    private func cycleChart(_ cg: CGContext, report: DoctorReport, x margin: CGFloat = PDFDrawing.margin,
                            y: CGFloat, width: CGFloat, chartHeight: CGFloat = 110) -> CGFloat {
        let labelHeight: CGFloat = 26
        /// Kept free of bars on the right, for the labels of the two lines.
        let labelGutter: CGFloat = 44
        let baseline = y + chartHeight
        let maxValue = CGFloat(min(max(report.cycleLengths.max() ?? 0, DoctorReport.longCycleDays + 7), Self.chartLimit))
        let slot = (width - labelGutter) / CGFloat(max(report.cycleLengths.count, 1))
        let barWidth = min(44, slot * 0.6)

        for limit in [DoctorReport.shortCycleDays, DoctorReport.longCycleDays] {
            let lineY = baseline - chartHeight * CGFloat(limit) / maxValue
            cg.saveGState()
            cg.setStrokeColor(PDFDrawing.muted.cgColor)
            cg.setLineWidth(0.5)
            cg.setLineDash(phase: 0, lengths: [3, 3])
            cg.move(to: CGPoint(x: margin, y: lineY))
            cg.addLine(to: CGPoint(x: margin + width, y: lineY))
            cg.strokePath()
            cg.restoreGState()
            PDFDrawing.text("\(limit) days", at: CGPoint(x: margin + width - 34, y: lineY + 1),
                            font: PDFDrawing.font(8), color: PDFDrawing.muted)
        }

        for (index, length) in report.cycleLengths.enumerated() {
            let mark = report.longCycleIndexes.contains(index) ? "long" : report.shortCycleIndexes.contains(index) ? "short" : nil
            let barHeight = chartHeight * min(CGFloat(length) / maxValue, 1)
            let x = margin + CGFloat(index) * slot + (slot - barWidth) / 2
            let bar = CGRect(x: x, y: baseline - barHeight, width: barWidth, height: barHeight)
            cg.setFillColor((mark != nil ? PDFDrawing.accent.withAlphaComponent(0.55) : PDFDrawing.accent).cgColor)
            cg.addPath(UIBezierPath(roundedRect: bar, cornerRadius: 3).cgPath)
            cg.fillPath()
            if length > Self.chartLimit {
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(CGRect(x: bar.minX, y: bar.minY + 12, width: bar.width, height: 3))
            }
            // A white patch, so a dashed line never runs through the number.
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(CGRect(x: bar.midX - 10, y: bar.minY - 13, width: 20, height: 11))
            PDFDrawing.text("\(length)", in: CGRect(x: x - 10, y: bar.minY - 14, width: barWidth + 20, height: 12),
                            font: PDFDrawing.font(9, weight: .semibold), alignment: .center)
            let start = index < report.cycleStarts.count
                ? report.cycleStarts[index].formatted(.dateTime.month(.abbreviated).day()) : ""
            PDFDrawing.text(start, in: CGRect(x: x - 14, y: baseline + 4, width: barWidth + 28, height: 12),
                            font: PDFDrawing.font(8.5), color: PDFDrawing.muted, alignment: .center)
            if let mark {
                PDFDrawing.text(mark, in: CGRect(x: x - 14, y: baseline + 15, width: barWidth + 28, height: 11),
                                font: PDFDrawing.font(8, weight: .semibold), color: PDFDrawing.accent, alignment: .center)
            }
        }
        PDFDrawing.rule(cg, from: CGPoint(x: margin, y: baseline), to: CGPoint(x: margin + width, y: baseline), color: PDFDrawing.muted)
        let noteHeight = PDFDrawing.paragraph(Self.rangeNote, in: CGRect(x: margin, y: baseline + labelHeight + 2, width: width, height: 24),
                                              font: PDFDrawing.font(8), color: PDFDrawing.muted)
        return baseline + labelHeight + 2 + noteHeight + 10
    }

    private func symptomRows(_ cg: CGContext, _ symptoms: [SymptomCount], x margin: CGFloat = PDFDrawing.margin,
                             y: CGFloat, width: CGFloat) -> CGFloat {
        let rowHeight: CGFloat = 16
        let maxCount = CGFloat(symptoms.map(\.count).max() ?? 1)
        let labelWidth = min(150, width * 0.5)
        let barX = margin + labelWidth
        let barWidth = width - labelWidth - 40
        var y = y
        for symptom in symptoms {
            PDFDrawing.text(symptom.label, in: CGRect(x: margin, y: y, width: labelWidth - 10, height: rowHeight), font: PDFDrawing.font(10))
            let bar = CGRect(x: barX, y: y + 4, width: max(2, barWidth * CGFloat(symptom.count) / maxCount), height: 8)
            cg.setFillColor(PDFDrawing.accent.withAlphaComponent(0.7).cgColor)
            cg.addPath(UIBezierPath(roundedRect: bar, cornerRadius: 2).cgPath)
            cg.fillPath()
            PDFDrawing.text("\(symptom.count)", in: CGRect(x: barX + barWidth + 6, y: y, width: 34, height: rowHeight),
                            font: PDFDrawing.font(10, weight: .semibold))
            y += rowHeight
        }
        return y + 12
    }

    /// The title above a weekly chart and the week labels and gap below it.
    private static let weeklyChartLabels: CGFloat = 16 + 26

    private func weeklyChart(_ cg: CGContext, series: (title: String, values: [Int]), y: CGFloat, width: CGFloat, chartHeight: CGFloat) -> CGFloat {
        let (title, values) = series
        let margin = PDFDrawing.margin
        PDFDrawing.text(title, at: CGPoint(x: margin, y: y), font: PDFDrawing.font(10.5, weight: .medium))
        let top = y + 16
        let baseline = top + chartHeight
        let maxValue = CGFloat(max(values.max() ?? 0, 1))
        let slot = width / CGFloat(max(values.count, 1))
        let barWidth = min(30, slot * 0.5)
        for (index, value) in values.enumerated() {
            let x = margin + CGFloat(index) * slot + (slot - barWidth) / 2
            let barHeight = chartHeight * CGFloat(value) / maxValue
            if value > 0 {
                let bar = CGRect(x: x, y: baseline - barHeight, width: barWidth, height: barHeight)
                cg.setFillColor(PDFDrawing.accent.withAlphaComponent(0.75).cgColor)
                cg.addPath(UIBezierPath(roundedRect: bar, cornerRadius: 2).cgPath)
                cg.fillPath()
            }
            PDFDrawing.text("\(value)", in: CGRect(x: x - 10, y: baseline - barHeight - 12, width: barWidth + 20, height: 11),
                            font: PDFDrawing.font(8.5), color: value > 0 ? PDFDrawing.ink : PDFDrawing.muted, alignment: .center)
            let weeksAgo = values.count - 1 - index
            PDFDrawing.text(weeksAgo == 0 ? "This week" : "\(weeksAgo) wk ago",
                            in: CGRect(x: x - 16, y: baseline + 3, width: barWidth + 32, height: 10),
                            font: PDFDrawing.font(7.5), color: PDFDrawing.muted, alignment: .center)
        }
        PDFDrawing.rule(cg, from: CGPoint(x: margin, y: baseline), to: CGPoint(x: margin + width, y: baseline), color: PDFDrawing.muted)
        return baseline + 26
    }

    /// The disclaimer, drawn last so it is the last line of the page.
    private func footer(_ cg: CGContext, page: CGRect) {
        let margin = PDFDrawing.margin
        PDFDrawing.rule(cg, from: CGPoint(x: margin, y: page.maxY - margin - 20), to: CGPoint(x: page.maxX - margin, y: page.maxY - margin - 20))
        PDFDrawing.text(Self.disclaimer, in: CGRect(x: margin, y: page.maxY - margin - 14, width: page.width - 2 * margin, height: 14),
                        font: PDFDrawing.font(9), color: PDFDrawing.muted)
    }
}
