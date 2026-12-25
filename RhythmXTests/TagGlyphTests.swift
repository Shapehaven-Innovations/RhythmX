import UIKit
import XCTest
@testable import RhythmX

/// The circle grids: every library tag there has its own SF Symbol, and the reorganised tags keep their rules.
final class TagGlyphTests: XCTestCase {
    private let gridCategories: [TagCategory] = [.mood, .dietary, .exercise, .medication, .cervicalMucus, .intimacy]

    func testCircleCategoriesUseTheGlyphGrid() {
        for category in gridCategories {
            XCTAssertEqual(TagFormLogic.bodyKind(for: category), .glyphGrid, category.rawValue)
        }
    }

    func testEveryGridTagHasItsOwnSymbolThatExists() {
        for category in gridCategories + [.basalTemp] {
            var seen: [String: String] = [:]
            for value in TagLibrary.tags[category] ?? [] where value != "Elevated BBT" {
                let pick = TagPick(category: category, value: value)
                guard let symbol = TagGlyph.symbols[pick.raw] else {
                    XCTFail("\(pick.raw) has no symbol")
                    continue
                }
                XCTAssertNotNil(UIImage(systemName: symbol), "\(pick.raw): \(symbol) is not on this iOS")
                XCTAssertNil(seen[symbol], "\(pick.raw) shares \(symbol) with \(seen[symbol] ?? "")")
                seen[symbol] = pick.raw
            }
        }
    }

    func testOtherTagsMovedToSymptom() {
        let moved = ["Poor Sleep", "Water Retention", "Hot Flashes", "Night Sweats", "Mild Cramping"]
        XCTAssertEqual(TagLibrary.tags[.other], [])
        for value in moved {
            XCTAssertNotEqual((TagLibrary.tags[.symptom] ?? []).contains(value), TagLibrary.retiredSymptoms.contains(value), value)
            XCTAssertEqual(TagLibrary.equivalent("Other:\(value)"), ["Other:\(value)", "Symptom:\(value)"])
            XCTAssertEqual(TagLibrary.equivalent("Symptom:\(value)"), ["Other:\(value)", "Symptom:\(value)"])
        }
        XCTAssertEqual(TagLibrary.equivalent("Other:Acne"), ["Other:Acne"])
    }

    func testOtherLeavesTheStripButStaysAvailable() {
        for mode in [TrackingMode.cycle, .planning, .menopause] {
            XCTAssertFalse(TagLibrary.stripCategories(for: mode).contains(.other))
            XCTAssertTrue(TagFormLogic.orderedCategories(for: mode).contains(.other))
        }
    }

    func testMenopauseSymptomRowsDoNotRepeatMenopauseTags() {
        let values = TagFormLogic.rows(for: .symptom, selection: TagSelection(), mode: .menopause).map(\.pick.value)
        for value in ["Hot Flashes", "Night Sweats", "Poor Sleep"] {
            XCTAssertFalse(values.contains(value), value)
        }
        XCTAssertTrue(values.contains("Bloating"))
        XCTAssertFalse(values.contains("Water Retention"), "retired")
    }

    func testBasalRowsAreTheThreeLevels() {
        let rows = TagFormLogic.rows(for: .basalTemp, selection: TagSelection())
        XCTAssertEqual(rows.map(\.pick.value), ["Low BBT", "Medium BBT", "High BBT"])
    }

    func testOneBasalLevelAtATime() {
        let low = TagPick(category: .basalTemp, value: "Low BBT")
        let high = TagPick(category: .basalTemp, value: "High BBT")
        let exact = TagPick(category: .basalTemp, value: "97.8")
        var selection = TagSelection()
        selection.add(exact)
        TagFormLogic.chooseBasalLevel(low, in: &selection)
        TagFormLogic.chooseBasalLevel(high, in: &selection)
        XCTAssertEqual(selection.items.map(\.pick), [exact, high])
        TagFormLogic.chooseBasalLevel(high, in: &selection)
        XCTAssertEqual(selection.items.map(\.pick), [exact])
    }

    @MainActor
    private func store(tags: String) -> EventStore {
        let store = EventStore(preview: true)
        store.events = [Event(eventType: .luteal, date: Date(), note: "", tags: tags)]
        return store
    }

    @MainActor
    func testANewBasalLevelReplacesTheStoredOne() {
        let store = store(tags: "Basal Temp:Elevated BBT, Mood:Calm")
        XCTAssertTrue(store.logTag("Basal Temp:Low BBT", on: Date(), mode: .cycle))
        XCTAssertEqual(TagParser.split(store.events[0].tags), ["Mood:Calm", "Basal Temp:Low BBT"])
    }

    @MainActor
    func testElevatedAndHighAreOneReadingPerDay() {
        let store = store(tags: "Basal Temp:Elevated BBT")
        XCTAssertFalse(store.logTag("Basal Temp:High BBT", on: Date(), mode: .cycle))
    }

    @MainActor
    func testStrengthLandsOnTheOlderOtherTag() {
        let store = store(tags: "Other:Poor Sleep")
        XCTAssertTrue(store.logTag("Symptom:Poor Sleep", on: Date(), mode: .cycle, intensity: .heavy))
        XCTAssertEqual(store.events[0].tags, "Other:Poor Sleep")
        XCTAssertEqual(store.events[0].intensity(for: "Other:Poor Sleep"), .heavy)
    }

    func testDoctorReportCountsTagsThatMovedFromOther() {
        let events = [Event(eventType: .luteal, date: Date().addingTimeInterval(-86_400 * 2), note: "", tags: "Other:Poor Sleep, Other:Acne"),
                      Event(eventType: .luteal, date: Date(), note: "", tags: "Symptom:Poor Sleep")]
        let top = DoctorReportBuilder.topSymptoms(in: events)
        XCTAssertEqual(top.map(\.label), ["Poor Sleep"])
        XCTAssertEqual(top.map(\.count), [2])
    }

    func testDietaryTags() {
        XCTAssertEqual(TagLibrary.tags[.dietary],
                       ["Chocolate Craving", "Salty Craving", "Increased Appetite", "Decreased Appetite",
                        "Sweet Craving", "Carbohydrate Craving", "Increased Thirst"])
    }
}
