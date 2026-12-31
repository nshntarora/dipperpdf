import AppKit
import XCTest
@testable import DipperPDF

final class AppModelTests: XCTestCase {
    func testCatalogRegistersAllPDFToolsWithUniqueIdentity() {
        XCTAssertEqual(Set(PDFTool.allCases), [.compress, .merge, .rotate, .remove, .extract, .split, .number, .reverse, .metadata, .text, .watermark, .crop, .annotations, .unlock, .repair, .compare, .redact])
        XCTAssertEqual(Set(PDFTool.allCases.map(\.id)).count, PDFTool.allCases.count)
        let homeTools = PDFTool.homeGroups.flatMap(\.tools)
        XCTAssertEqual(Set(homeTools), Set(PDFTool.allCases))
        XCTAssertEqual(homeTools.count, PDFTool.allCases.count)
        for tool in PDFTool.allCases {
            XCTAssertFalse(tool.title.isEmpty)
            XCTAssertFalse(tool.subtitle.isEmpty)
            XCTAssertFalse(tool.symbol.isEmpty)
            XCTAssertNotNil(NSImage(systemSymbolName: tool.symbol, accessibilityDescription: nil), tool.title)
        }
    }

    func testFileIdentityAndDisplayName() {
        let url = URL(fileURLWithPath: "/tmp/My document.pdf")
        let file = PDFFile(url: url, data: Data(repeating: 0, count: 1024), pageCount: 1)
        let other = PDFFile(url: url, data: file.data, pageCount: 1)
        XCTAssertEqual(file.name, "My document.pdf")
        XCTAssertEqual(file.size, ByteCountFormatter.string(fromByteCount: 1024, countStyle: .file))
        XCTAssertNotEqual(file.id, other.id)
    }

    func testCompressionPresetsHaveOrderedResolutionAndQuality() {
        XCTAssertEqual(CompressionLevel.allCases, [.light, .balanced, .strong])
        XCTAssertEqual(CompressionLevel.allCases.map(\.dpi), [250, 150, 96])
        XCTAssertEqual(CompressionLevel.allCases.map(\.quality), [0.85, 0.65, 0.4])
        for level in CompressionLevel.allCases {
            XCTAssertTrue(level.detail.contains("\(level.dpi) dpi"))
        }
    }

    func testIndiaNightEasterEggUsesRegionAndLocalNightHours() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata"))

        func date(hour: Int, minute: Int = 0) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: hour, minute: minute)))
        }

        for hour in [20, 0, 5] {
            XCTAssertTrue(IndiaNightEasterEgg.isEligible(regionCode: "IN", date: try date(hour: hour), calendar: calendar), "Expected hour \(hour) to qualify")
        }
        XCTAssertTrue(IndiaNightEasterEgg.isEligible(regionCode: "in", date: try date(hour: 5, minute: 59), calendar: calendar))
        XCTAssertFalse(IndiaNightEasterEgg.isEligible(regionCode: "IN", date: try date(hour: 6), calendar: calendar))
        XCTAssertFalse(IndiaNightEasterEgg.isEligible(regionCode: "IN", date: try date(hour: 19, minute: 59), calendar: calendar))
        XCTAssertFalse(IndiaNightEasterEgg.isEligible(regionCode: "US", date: try date(hour: 22), calendar: calendar))
        XCTAssertFalse(IndiaNightEasterEgg.isEligible(regionCode: nil, date: try date(hour: 22), calendar: calendar))
    }

    func testEveryDomainErrorHasActionableDescription() throws {
        for error in [PDFError.invalid, .encrypted, .permission, .processing, .save, .sourceOverwrite, .pageSelection, .extractionSelection, .splitCount, .numberingSettings, .noText, .watermarkSettings, .croppingSettings, .notEncrypted, .incorrectPassword, .restrictedPDF] {
            XCTAssertFalse(try XCTUnwrap(error.errorDescription).isEmpty)
        }
    }
    func testTypedPageRangesNormalizeDuplicatesAndUseZeroBasedIndices() throws {
        let pages = try PageSelection.parse(" 1–3, 5, 2, 5-6 ", pageCount: 6)
        XCTAssertEqual(pages, [0, 1, 2, 4, 5])
        XCTAssertEqual(PageSelection.format(pages), "1–3, 5–6")
        XCTAssertEqual(try PageSelection.parse(PageSelection.format(pages), pageCount: 6), pages)
        XCTAssertEqual(try PageSelection.parse("  ", pageCount: 6), [])
        XCTAssertEqual(PageSelection.format([]), "")
    }

    func testTypedPageRangesRejectMalformedReversedAndOutOfBoundsValues() {
        for text in ["0", "7", "2-1", "1-7", "-1", "1-", "1,,2", "1,", "abc", "1-2-3", "1.5", "999999999999999999999999"] {
            XCTAssertThrowsError(try PageSelection.parse(text, pageCount: 6), text)
        }
    }

}

extension AppModelTests {
    func testEverydaySearchAndFileCounts() {
        XCTAssertTrue(PDFTool.compress.matches("MAKE SMALLER"))
        XCTAssertTrue(PDFTool.redact.matches("hide information"))
        XCTAssertTrue(PDFTool.extract.matches("save a few pages"))
        XCTAssertEqual(PDFTool.allCases.filter { $0.accepts(2) }, [.merge, .compare])
        XCTAssertEqual(PDFTool.allCases.filter { $0.accepts(3) }, [.merge])
    }

    @MainActor
    func testContinueProtectsEveryOriginal() async throws {
        let bytes = try PDFTestCase.pdf(labels: ["One", "Two"])
        let sources = ["a.pdf", "b.pdf"].map { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + $0) }
        let session = WorkspaceSession()
        session.open(.merge)
        let merge = MergeModel()
        session.attach(merge, to: .merge)
        merge.files = sources.map { PDFFile(url: $0, data: bytes, pageCount: 2) }
        let result = PDFResult(data: bytes, suggestedName: "merged.pdf")
        session.open(.extract, output: result)
        let extract = ExtractModel(saveDestination: { _ in sources[1] })
        session.attach(extract, to: .extract)
        await extract.waitForCompletion()
        XCTAssertEqual(extract.files.first?.sources, sources)
        XCTAssertEqual(extract.files.first?.name, "merged.pdf")
        XCTAssertEqual(extract.thumbnails.count, 2)
        extract.setSelection([0])
        extract.prepare()
        await extract.waitForCompletion()
        extract.save()
        await extract.waitForCompletion()
        XCTAssertEqual(extract.error, PDFError.sourceOverwrite.localizedDescription)
        XCTAssertNotNil(extract.result)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sources[1].path))
    }
}

extension AppModelTests {
    @MainActor
    func testUndoRotationAndMergeOrder() {
        let undo = UndoManager()
        undo.groupsByEvent = false
        let rotate = RotateModel()
        rotate.undoManager = undo
        rotate.selection = [0]
        undo.beginUndoGrouping()
        rotate.rotate(by: 90)
        undo.endUndoGrouping()
        undo.undo()
        XCTAssertFalse(rotate.hasChanges)
        undo.redo()
        XCTAssertEqual(rotate.rotations[0], 90)

        let merge = MergeModel()
        merge.undoManager = undo
        let files = ["first", "second"].map { PDFFile(url: URL(fileURLWithPath: $0), data: Data(), pageCount: 1) }
        merge.files = files
        undo.beginUndoGrouping()
        merge.nudge(files[0].id, by: 1)
        undo.endUndoGrouping()
        XCTAssertEqual(merge.files.first?.id, files[1].id)
        undo.undo()
        XCTAssertEqual(merge.files.first?.id, files[0].id)
    }
}
