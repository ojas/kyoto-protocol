import XCTest
import PDFKit
import UIKit
@testable import KyotoProtocol

final class WalkthroughTests: XCTestCase {
    func testSyntheticComparisonAndTracking() throws {
        let analysis = FrameAnalysis(try Photos.preview(Photos.sample()))
        XCTAssertEqual(analysis.candidates.count, 2, "Each diffuser should produce one marker in the bundled courtyard.")
        let left = try XCTUnwrap(analysis.candidates.min { $0.distance(to: Spot(x: 0.18, y: 0.31)) < $1.distance(to: Spot(x: 0.18, y: 0.31)) })
        let right = try XCTUnwrap(analysis.candidates.min { $0.distance(to: Spot(x: 0.86, y: 0.27)) < $1.distance(to: Spot(x: 0.86, y: 0.27)) })
        XCTAssertLessThan(left.distance(to: Spot(x: 0.18, y: 0.31)), 0.04)
        XCTAssertLessThan(right.distance(to: Spot(x: 0.86, y: 0.27)), 0.04)
        XCTAssertEqual(analysis.comparison([left,right]), "A appears warmer than B.")
        XCTAssertEqual(analysis.comparison([right,left]), "B appears warmer than A.")
        var tracker = LightTracker()
        XCTAssertTrue(tracker.update([left,right]).isEmpty)
        let stable = tracker.update([left,right])
        let shifted = tracker.update([right, Spot(x: left.x + 0.01, y: left.y)])
        XCTAssertEqual(stable.map(\.id), shifted.map(\.id))
        XCTAssertTrue(tracker.update([]).isEmpty)
    }

    func testPreviewCropMapsToStillAndBack() {
        let left = Spot(x: 0, y: 0.5)
        let full = left.inStill(previewAspect: 9.0/16, stillAspect: 3.0/4)
        XCTAssertEqual(full.x, 0.125, accuracy: 0.00001)
        XCTAssertEqual(full.y, 0.5)
        XCTAssertEqual(left.inStill(previewAspect: 0.75, stillAspect: 0.75), left)
    }

    private func flat(_ color: UIColor) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 96, height: 128), format: format).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 96, height: 128))
        }.cgImage!
    }

    private func pixel(_ image: CGImage, x: Int, y: Int) throws -> [UInt8] {
        let part = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        var rgb = [UInt8](repeating: 0, count: 4)
        try rgb.withUnsafeMutableBytes { bytes in
            let ctx = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            ctx.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return Array(rgb.prefix(3))
    }

    func testUncertainReadingsAndFiniteMask() throws {
        let center = Spot(x: 0.25, y: 0.25)
        for (color, label) in [(UIColor.white, "Clipped highlight"), (.black,"Too dim"),
                               (UIColor(red: 0.2, green: 0.8, blue: 0.2, alpha: 1), "Colored or ambiguous")] {
            let reading = FrameAnalysis(flat(color)).reading(at: center)
            XCTAssertNil(reading.warmth); XCTAssertEqual(reading.quality, label)
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let mixed = UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96), format: format).image { ctx in
            for x in 0..<96 {
                // Equal luminance under the sampler's 3:6:1 weights; large opposing R/B ratios.
                let color = x.isMultiple(of: 2) ? UIColor(red: 0.8, green: 0.5, blue: 0.3, alpha: 1)
                    : UIColor(red: 0.4, green: 0.6, blue: 0.9, alpha: 1)
                color.setFill()
                ctx.fill(CGRect(x: x, y: 0, width: 1, height: 96))
            }
        }
        let mixedReading = FrameAnalysis(try XCTUnwrap(mixed.cgImage)).reading(at: center)
        XCTAssertNil(mixedReading.warmth)
        XCTAssertEqual(mixedReading.quality, "Mixed color")
        let original = flat(.gray)
        let result = try Renderer.proposed(original, fixture: center, adjustment: Adjustment())
        XCTAssertNotEqual(try pixel(result, x: 24, y: 32), try pixel(original, x: 24, y: 32))
        XCTAssertEqual(try pixel(result, x: 84, y: 112), try pixel(original, x: 84, y: 112))
        let noShield = try Renderer.proposed(original, fixture: center, adjustment: Adjustment(warmth: 0.45, intensity: -0.18, spill: 0))
        XCTAssertNotEqual(try pixel(result, x: 42, y: 32), try pixel(noShield, x: 42, y: 32))
    }

    func testOriginalSurvivesEditsReopenAndPDF() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ProjectStore(root: folder), data = try Photos.sample()
        var project = Project(original: .sample, sources: [], fixture: Spot(x: 0.86, y: 0.27))
        try store.create(project, original: data)
        project.viewpoint = "At the garden gate"
        project.visibility = Spot(x: 0.4, y: 0.8)
        project.adjustment.spill = 0.8
        try store.save(project)
        XCTAssertEqual(try store.list(), [project])
        XCTAssertEqual(try store.photo(project), data)
        XCTAssertThrowsError(try store.create(project, original: Data()))
        XCTAssertThrowsError(try store.addVisit(to: project, data: data, record: .sample, differences: [],
                                               conditions: "", observation: "", handoff: ""))
        let original = try Photos.preview(data), proposed = try Renderer.proposed(original, fixture: project.fixture, adjustment: project.adjustment)
        let url = try ProposalPDF.make(project: project, original: original, proposed: proposed)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let attachment = XCTAttachment(contentsOfFile: url)
        attachment.name = "Synthetic courtyard board proposal.pdf"
        attachment.lifetime = .keepAlways
        add(attachment)
        let pdf = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertEqual(pdf.pageCount, 1)
        let text = try XCTUnwrap(pdf.string)
        for label in [project.originalLabel, "Proposed · simulation", "Approve a trial on one post.", project.change] {
            XCTAssertTrue(text.contains(label), text)
        }
        XCTAssertFalse(text.contains("Installed"))
    }

    func testVisitStorageAndMismatchRulesWithMockMetadata() throws {
        var record = CaptureRecord(hardware: "mock", cameraID: "rear", lens: "wide", front: false, iso: 100,
            seconds: 0.02, gains: [1.3, 1, 1.2], lockedWB: true, focus: 0.8, width: 3024, height: 4032)
        let project = Project(original: record, sources: [], fixture: Spot(x: 0.4, y: 0.4))
        XCTAssertTrue(record.mismatches(from: project.original).isEmpty)
        record.iso = 200; record.lockedWB = false
        let differences = record.mismatches(from: project.original)
        XCTAssertEqual(differences.count, 2)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ProjectStore(root: folder)
        try store.create(project, original: Data([1]))
        let updated = try store.addVisit(to: project, data: Data([2]), record: record, differences: differences,
                                         conditions: "dry", observation: "mock", handoff: "test")
        XCTAssertEqual(try store.list(), [updated])
        XCTAssertEqual(try store.photo(updated, installed: true), Data([2]))
        XCTAssertEqual(try store.photo(updated), Data([1]))
    }
}
