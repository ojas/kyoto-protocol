import Foundation
import ImageIO
import UIKit

struct Spot: Codable, Equatable {
    var x: Double
    var y: Double

    /// The video feed can be a center crop of the still sensor's field of view.
    func inStill(previewAspect: Double, stillAspect: Double) -> Spot {
        Spot(x: 0.5 + (x-0.5) * min(1, previewAspect/stillAspect),
             y: 0.5 + (y-0.5) * min(1, stillAspect/previewAspect))
    }

    func distance(to other: Spot) -> Double { hypot(x - other.x, y - other.y) }
}

struct CaptureRecord: Codable, Equatable {
    var date = Date()
    var synthetic = false
    var hardware: String
    var cameraID: String
    var lens: String
    var front: Bool
    var iso: Float
    var seconds: Double
    var gains: [Float]
    var lockedWB: Bool
    var focus: Float
    var width: Int
    var height: Int
    var zoom: Double?
    var aperture: Double?
    var reference = "Relative visible-surface RGB in one frame. No calibrated reference."

    static let sample = CaptureRecord(synthetic: true, hardware: "Bundled synthetic scene",
        cameraID: "sample", lens: "Synthetic courtyard", front: false, iso: 0, seconds: 0,
        gains: [], lockedWB: false, focus: 0, width: 1086, height: 1448,
        reference: "Single synthetic RGB image. No physical measurement.")

    var summary: String {
        if synthetic { return hardware }
        return "\(hardware) · \(lens) · ISO \(Int(iso)) · \(String(format: "%.1f", seconds * 1000)) ms · WB \(lockedWB ? "locked" : "automatic")"
    }

    func mismatches(from original: Self) -> [String] {
        var result = [String]()
        if hardware != original.hardware || cameraID != original.cameraID { result.append("Device or lens changed") }
        if abs(iso - original.iso) > max(1, original.iso * 0.04) { result.append("ISO differs") }
        if abs(seconds - original.seconds) > max(0.0001, original.seconds * 0.04) { result.append("Exposure time differs") }
        if !lockedWB || !original.lockedWB || gains.count != 3 || original.gains.count != 3 ||
            zip(gains, original.gains).contains(where: { abs($0 - $1) > 0.04 }) { result.append("White balance differs or was automatic") }
        if abs(focus - original.focus) > 0.04 { result.append("Focus differs") }
        if let previous = original.zoom, abs((zoom ?? 0)-previous) > 0.01 { result.append("Zoom differs") }
        if let previous = original.aperture, abs((aperture ?? 0)-previous) > 0.01 { result.append("Aperture differs") }
        if width != original.width || height != original.height { result.append("Photo dimensions differ") }
        return result
    }
}

struct Adjustment: Codable, Equatable {
    var warmth = 0.45
    var intensity = -0.18
    var spill = 0.35
}

struct Visit: Codable, Equatable {
    var file: String
    var record: CaptureRecord
    var mismatches: [String]
    var conditions: String
    var observation: String
    var handoff: String
}

struct Project: Codable, Identifiable, Equatable {
    var id = UUID()
    var original: CaptureRecord
    var sources: [Spot]
    var fixture: Spot
    var adjustment = Adjustment()
    var visibility: Spot?
    var spillArea: Spot?
    var viewpoint = ""
    var change = "Trial a warmer, shielded lamp on the selected post."
    var schedule = "Keep the existing operating hours during the trial."
    var task = "Walk the path and check that the curb is easy to see."
    var spillNote = "Check light reaching nearby windows and planting beds."
    var visit: Visit?

    var title: String { original.synthetic ? "Sample courtyard" : "Courtyard study" }
    var originalLabel: String { original.synthetic ? "Original · synthetic scene" : "Original · photograph" }
}

struct FieldError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Photos {
    static func preview(_ data: Data, limit: Int = 1400) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: limit
              ] as CFDictionary) else { throw FieldError("The photograph could not be opened.") }
        return image
    }

    static func sample() throws -> Data {
        guard let url = Bundle.main.url(forResource: "Courtyard", withExtension: "jpg") else {
            throw FieldError("The bundled courtyard is missing.")
        }
        return try Data(contentsOf: url)
    }
}

/// Immutable photo files are published before the atomic manifest that references them.
struct ProjectStore {
    var root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Kyoto Studies", isDirectory: true)
    private func folder(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }

    func list() throws -> [Project] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles).compactMap { dir in
                guard UUID(uuidString: dir.lastPathComponent) != nil else { return nil }
                let file = dir.appendingPathComponent("study.json")
                guard FileManager.default.fileExists(atPath: file.path) else { return nil }
                return try JSONDecoder().decode(Project.self, from: Data(contentsOf: file))
            }.sorted { $0.original.date > $1.original.date }
    }

    func create(_ project: Project, original: Data) throws {
        var directory = root
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        let dir = folder(project.id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        do {
            try original.write(to: dir.appendingPathComponent("original.jpg"), options: .withoutOverwriting)
            try save(project)
        } catch {
            try? fm.removeItem(at: dir)
            throw error
        }
    }

    func save(_ project: Project) throws {
        try JSONEncoder().encode(project).write(to: folder(project.id).appendingPathComponent("study.json"), options: .atomic)
    }

    func photo(_ project: Project, installed: Bool = false) throws -> Data {
        let name: String
        if installed {
            guard let visit = project.visit else { throw FieldError("No installed photograph yet.") }
            name = visit.file
        } else { name = "original.jpg" }
        return try Data(contentsOf: folder(project.id).appendingPathComponent(name))
    }

    func addVisit(to project: Project, data: Data, record: CaptureRecord, differences: [String],
                  conditions: String, observation: String, handoff: String) throws -> Project {
        guard !record.synthetic, !project.original.synthetic else {
            throw FieldError("A matched visit requires two camera captures.")
        }
        let name = "visit-\(UUID().uuidString).jpg"
        let url = folder(project.id).appendingPathComponent(name)
        var updated = project
        updated.visit = Visit(file: name, record: record, mismatches: differences, conditions: conditions,
                              observation: observation, handoff: handoff)
        try data.write(to: url, options: .withoutOverwriting)
        do { try save(updated) } catch { try? FileManager.default.removeItem(at: url); throw error }
        return updated
    }
}
