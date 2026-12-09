import CoreGraphics
import Foundation

struct Reading {
    var warmth: Double?
    var quality: String
}

/// Top-left image coordinates shared by detection, manual taps, and the local mask.
struct FrameAnalysis {
    let width: Int
    let height: Int
    private let pixels: [UInt8]
    let candidates: [Spot]

    init(_ image: CGImage) {
        let scale = min(1, 224.0 / Double(max(image.width, image.height)))
        let w = max(1, Int(Double(image.width) * scale)), h = max(1, Int(Double(image.height) * scale))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: 4 * w, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            context?.interpolationQuality = .medium
            context?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        width = w
        height = h
        pixels = bytes
        candidates = Self.detect(bytes, w, h)
    }

    private static func detect(_ bytes: [UInt8], _ w: Int, _ h: Int) -> [Spot] {
        let count = w * h
        var light = [Int](repeating: 0, count: count)
        var histogram = [Int](repeating: 0, count: 256)
        for i in 0..<count {
            let j = i * 4
            light[i] = (Int(bytes[j]) * 3 + Int(bytes[j+1]) * 6 + Int(bytes[j+2])) / 10
            histogram[light[i]] += 1
        }
        var above = 0, threshold = 135
        for bin in stride(from: 255, through: 135, by: -1) {
            above += histogram[bin]
            if above >= max(8, count / 50) { threshold = bin; break }
        }
        // Keep isolated gaps in a twilight sky below the two lamp diffusers.
        let brightest = histogram.lastIndex { $0 > 0 } ?? 0
        threshold = max(threshold, Int(Double(brightest) * 0.67))
        var regions = [(Spot, Double)]()
        for start in 0..<count where light[start] >= threshold {
            var queue = [start], index = 0, sumX = 0, sumY = 0, peak = light[start]
            light[start] = 0
            while index < queue.count {
                let i = queue[index], x = i % w, y = i / w
                index += 1
                sumX += x
                sumY += y
                for n in [x > 0 ? i-1 : -1, x+1 < w ? i+1 : -1, y > 0 ? i-w : -1, y+1 < h ? i+w : -1]
                where n >= 0 && light[n] >= threshold {
                    peak = max(peak, light[n])
                    light[n] = 0
                    queue.append(n)
                }
            }
            let area = Double(queue.count)
            guard queue.count >= 3, queue.count < count / 24 else { continue }
            let center = Spot(x: (Double(sumX)/area+0.5)/Double(w), y: (Double(sumY)/area+0.5)/Double(h))
            regions.append((center, Double(peak) * sqrt(area)))
        }
        // Panes of a single lantern can form several disconnected bright components.
        var centers = [Spot]()
        for (point, _) in regions.sorted(by: { $0.1 > $1.1 }) {
            if centers.allSatisfy({ $0.distance(to: point) > 0.06 }) { centers.append(point) }
            if centers.count == 8 { break }
        }
        return centers
    }

    func reading(at spot: Spot) -> Reading {
        let cx = Int(spot.x * Double(width)), cy = Int(spot.y * Double(height))
        let radius = max(2, min(width, height) / 60)
        var colors = [(r: Double, g: Double, b: Double, light: Double)]()
        for y in max(0, cy-radius)...min(height-1, cy+radius) {
            for x in max(0, cx-radius)...min(width-1, cx+radius) {
                let i = 4 * (y * width + x)
                let r = Double(pixels[i]), g = Double(pixels[i+1]), b = Double(pixels[i+2])
                colors.append((r, g, b, 0.3*r + 0.6*g + 0.1*b))
            }
        }
        let bright = colors.sorted { $0.light > $1.light }.prefix(max(1, colors.count / 2))
        let n = Double(bright.count)
        func uncertain(_ quality: String) -> Reading { Reading(warmth: nil, quality: quality) }
        guard bright.map(\.light).reduce(0,+)/n >= 52 else { return uncertain("Too dim") }
        let clipped = bright.filter { max($0.r, $0.g, $0.b) >= 253 }.count
        guard Double(clipped)/n < 0.20 else { return uncertain("Clipped highlight") }
        let r = bright.map(\.r).reduce(0,+)/n, g = bright.map(\.g).reduce(0,+)/n, b = bright.map(\.b).reduce(0,+)/n
        guard g >= min(r,b) * 0.83, g <= max(r,b) * 1.2, min(r,b) > max(r,b)*0.12 else {
            return uncertain("Colored or ambiguous")
        }
        let scores = bright.map { log(($0.r + 8)/($0.b + 8)) }.sorted()
        // Check near-peak pixels on both sides of the median-brightness cutoff.
        let floor = (bright.first?.light ?? 0) * 0.82
        let neighborhood = colors.filter { $0.light >= floor }.map { log(($0.r + 8)/($0.b + 8)) }.sorted()
        if neighborhood[neighborhood.count*3/4] - neighborhood[neighborhood.count/4] > 0.72 {
            return uncertain("Mixed color")
        }
        return Reading(warmth: scores[scores.count/2], quality: "Readable")
    }

    func comparison(_ points: [Spot]) -> String {
        guard points.count == 2 else { return points.isEmpty ? "Tap a light to select A." : "Tap a second light to select B." }
        let a = reading(at: points[0]), b = reading(at: points[1])
        guard let first = a.warmth, let second = b.warmth else { return "Uncertain · A: \(a.quality) / B: \(b.quality)" }
        if abs(first-second) < 0.14 { return "A and B appear similar in warmth." }
        return first > second ? "A appears warmer than B." : "B appears warmer than A."
    }
}

struct TrackedLight: Identifiable {
    var id = UUID()
    var point: Spot
    var hits = 1
    var missed = 0
}

struct LightTracker {
    private var tracks = [TrackedLight]()

    mutating func update(_ points: [Spot]) -> [TrackedLight] {
        var available = points
        for i in tracks.indices {
            let last = tracks[i].point
            if let nearest = available.indices.min(by: { last.distance(to: available[$0]) < last.distance(to: available[$1]) }),
               last.distance(to: available[nearest]) < 0.065 {
                let next = available.remove(at: nearest)
                tracks[i].point = Spot(x: 0.3*last.x + 0.7*next.x, y: 0.3*last.y + 0.7*next.y)
                tracks[i].hits += 1
                tracks[i].missed = 0
            } else { tracks[i].missed += 1 }
        }
        tracks.removeAll { $0.missed > 2 }
        tracks += available.map { TrackedLight(point: $0) }
        return tracks.filter { $0.hits >= 2 && $0.missed == 0 }
    }
}
