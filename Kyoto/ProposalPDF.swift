import SwiftUI
import UIKit

enum ProposalPDF {
    static func make(project: Project, original: CGImage, proposed: CGImage) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Kyoto — One-post trial.pdf")
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let pdf = UIGraphicsPDFRenderer(bounds: bounds)
        try pdf.writePDF(to: url) { page in
            page.beginPage()
            let ink = UIColor(white: 0.12, alpha: 1)
            func text(_ string: String, _ rect: CGRect, _ font: UIFont, _ color: UIColor = .black) {
                (string as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading],
                                          attributes: [.font: font, .foregroundColor: color], context: nil)
            }
            let caption = UIFont.monospacedSystemFont(ofSize: 9, weight: .medium)
            let body = UIFont.systemFont(ofSize: 11)
            let bold = UIFont.systemFont(ofSize: 12, weight: .semibold)
            text("KYOTO PROTOCOL   /   COURTYARD FIELD STUDY", CGRect(x: 36, y: 32, width: 530, height: 14), caption)
            text("A one-post lighting trial", CGRect(x: 34, y: 54, width: 550, height: 48),
                 UIFont(name: "Georgia", size: 33) ?? .systemFont(ofSize: 33), ink)
            text("Request for the board · " + project.original.date.formatted(date: .long, time: .omitted),
                 CGRect(x: 36, y: 104, width: 540, height: 20), body)
            for (index, image) in [original, proposed].enumerated() {
                let panel = CGRect(x: 36 + CGFloat(index)*276, y: 140, width: 264, height: 274)
                UIColor(white: 0.08, alpha: 1).setFill()
                UIRectFill(panel)
                let factor = min(panel.width/CGFloat(image.width), panel.height/CGFloat(image.height))
                let size = CGSize(width: CGFloat(image.width)*factor, height: CGFloat(image.height)*factor)
                let rect = CGRect(x: panel.midX-size.width/2, y: panel.midY-size.height/2, width: size.width, height: size.height)
                UIImage(cgImage: image).draw(in: rect)
                let xy = CGPoint(x: rect.minX+rect.width*project.fixture.x, y: rect.minY+rect.height*project.fixture.y)
                let marker = UIBezierPath(ovalIn: CGRect(x: xy.x-10, y: xy.y-10, width: 20, height: 20))
                UIColor.black.withAlphaComponent(0.7).setStroke(); marker.lineWidth = 2; marker.stroke()
                UIColor.white.setStroke(); marker.lineWidth = 0.8; marker.stroke()
                text(index == 0 ? project.originalLabel : "Proposed · simulation",
                     CGRect(x: panel.minX, y: 422, width: panel.width, height: 22), bold)
            }
            let adj = project.adjustment
            text("Simulation controls   /   Warmth \(Int((adj.warmth*100).rounded()))%   ·   Intensity \(Int((adj.intensity*100).rounded()))%   ·   Spill reduction \(Int((adj.spill*100).rounded()))%",
                 CGRect(x: 36, y: 450, width: 540, height: 20), caption)
            func section(_ title: String, _ value: String, _ y: CGFloat, _ h: CGFloat) {
                text(title, CGRect(x: 36, y: y, width: 113, height: 30), bold)
                text(value, CGRect(x: 155, y: y, width: 421, height: h), body)
            }
            section("Fixture change", project.change, 489, 48)
            section("Operating hours", project.schedule, 546, 48)
            section("On-site checks", project.task + "\n" + project.spillNote, 604, 75)
            UIColor(white: 0.75, alpha: 1).setFill()
            UIRectFill(CGRect(x: 36, y: 690, width: 540, height: 1))
            text("Approve a trial on one post.", CGRect(x: 36, y: 705, width: 540, height: 26),
                 UIFont.systemFont(ofSize: 19, weight: .medium))
            text("Walk the route with a resident and photograph the result from the original viewpoint before deciding whether to extend the trial.",
                 CGRect(x: 36, y: 738, width: 535, height: 36), body)
        }
        return url
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
