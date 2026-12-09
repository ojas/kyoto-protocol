import SwiftUI

private struct Selection {
    var point: Spot
    var track: UUID?
    func resolve(_ frame: CameraFrame) -> Spot? {
        guard let track else { return point }
        return frame.lights.first { $0.id == track }?.point
    }
}

struct Scan: View {
    var paused: Bool
    let onLibrary: () -> Void
    let onCapture: (Photograph, [Spot], Spot, Double) -> Void
    @StateObject private var camera = Camera()
    @Environment(\.scenePhase) private var phase
    #if targetEnvironment(simulator)
    @State private var sample = true
    #else
    @State private var sample = false
    #endif
    @State private var sampleFrame: CameraFrame?
    @State private var sampleData: Data?
    @State private var front = false
    @State private var selections = [Selection]()
    @State private var nextSlot = 0
    @State private var error: String?
    private var frame: CameraFrame? { sample ? sampleFrame : camera.frame }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow("Kyoto Protocol")
                    Text("Courtyard scan").font(.system(.largeTitle, design: .serif))
                }
                Spacer()
                GlyphButton(name: "folder", label: "Saved projects", action: onLibrary)
                Menu {
                    Button(sample ? "Open live camera" : "Open sample courtyard") {
                        sample.toggle(); reset(); start()
                    }
                    if !sample {
                        if camera.hasOtherCamera {
                            Button("Switch to \(front ? "rear" : "front") camera") { front.toggle(); reset(); start() }
                        }
                        Button("Resume camera") { reset(); start() }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).background(Field.panel, in: Circle())
                }.accessibilityLabel("Camera options")
            }
            HStack {
                Image(systemName: sample ? "photo" : "viewfinder")
                Text(sample ? "SYNTHETIC COURTYARD" : "LIVE VIEWFINDER")
                Spacer()

            }.font(.system(.caption2, design: .monospaced).weight(.medium)).tracking(1.2).foregroundStyle(Field.quiet)
            ZStack {
                if let frame {
                    PhotoSurface(image: frame.image) { size in
                        Color.black.opacity(0.1).contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { xy in
                            select(Selection(point: location(xy, in: size), track: nil))
                        }
                        let lights = frame.lights.sorted { $0.point.x < $1.point.x }
                        ForEach(Array(lights.enumerated()), id: \.element.id) { index, light in
                            let slot = selections.firstIndex { $0.track == light.id }
                            Button { select(Selection(point: light.point, track: light.id)) } label: {
                                Marker(label: slot.map { $0 == 0 ? "A" : "B" }).frame(width: 44, height: 44)
                            }.accessibilityLabel("Light \(index+1)" + (slot.map { $0 == 0 ? ", source A" : ", source B" } ?? ""))
                                .position(x: light.point.x*size.width, y: light.point.y*size.height)
                        }
                        ForEach(selections.indices, id: \.self) { i in
                            if selections[i].track == nil {
                                Marker(label: i == 0 ? "A" : "B")
                                    .position(x: selections[i].point.x*size.width, y: selections[i].point.y*size.height)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "camera.aperture").font(.largeTitle).foregroundStyle(Field.amber)
                        Text(camera.status).multilineTextAlignment(.center)
                        if camera.denied { Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!) }
                        if !sample { Button("Open sample courtyard") { sample = true; reset(); start() } }
                    }.padding()
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Eyebrow("Apparent warmth")
                    Spacer()
                    if !selections.isEmpty { Button("Clear", action: reset).font(.caption) }
                }
                Text(comparison).font(.headline).fixedSize(horizontal: false, vertical: true)
                Text(sample ? "One image · shared color balance" : camera.status)
                    .font(.caption).foregroundStyle(Field.quiet)
                if let frame, !selections.isEmpty {
                    HStack {
                        ForEach(selections.indices, id: \.self) { i in
                            let quality = selections[i].resolve(frame).map { frame.analysis.reading(at: $0).quality } ?? "Lost"
                            Button {
                                nextSlot = i
                            } label: {
                                Text("\(i == 0 ? "A" : "B") · \(quality)").font(.caption.weight(.medium)).padding(7)
                                    .background(nextSlot == i ? Field.amber.opacity(0.18) : Field.panel, in: Capsule())
                            }.accessibilityHint("Tap, then tap a location to replace this source")
                        }
                    }
                }
            }
            Button { takePhoto() } label: { Label("Capture scene", systemImage: "camera") }
                .buttonStyle(FieldButton(primary: true)).disabled(frame == nil || (!sample && (!camera.ready || camera.busy)))
        }.padding(.horizontal, 16).padding(.vertical, 8)
        .onAppear { start() }.onDisappear { camera.stop() }
        .onChange(of: paused) { _, value in if value { camera.stop() } else { reset(); start() } }
        .onChange(of: phase) { _, value in
            if value == .background { camera.stop() }
            if value == .active, !paused, !sample, camera.frame == nil { reset(); start() }
        }
        .alert("Capture issue", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private var comparison: String {
        guard let frame else { return "Frame two visible lights." }
        let points = selections.compactMap { $0.resolve(frame) }
        if points.count < selections.count { return "Source lost · select it again or clear the pair." }
        return frame.analysis.comparison(points)
    }

    private func select(_ selection: Selection) {
        if let same = selections.firstIndex(where: { $0.track != nil && $0.track == selection.track }) {
            nextSlot = same
            return
        }
        if nextSlot < selections.count { selections[nextSlot] = selection } else { selections.append(selection) }
        nextSlot = selections.count == 1 ? 1 : 1-nextSlot
    }

    private func reset() { selections = []; nextSlot = 0 }

    private func start() {
        guard !paused else { return }
        if sample {
            camera.stop()
            if sampleFrame == nil {
                do {
                    let data = try Photos.sample(), image = try Photos.preview(data)
                    let analysis = FrameAnalysis(image)
                    sampleData = data
                    sampleFrame = CameraFrame(image: image, analysis: analysis, lights: analysis.candidates.map { TrackedLight(point: $0) })
                } catch { self.error = error.localizedDescription }
            }
        } else { camera.start(front: front) }
    }

    private func takePhoto() {
        guard let frame else { return }
        let points = selections.compactMap { $0.resolve(frame) }
        let fixture = points.last ?? frame.analysis.candidates.first ?? Spot(x: 0.5, y: 0.5)
        let aspect = Double(frame.image.width)/Double(frame.image.height)
        if sample, let sampleData {
            var record = CaptureRecord.sample
            record.date = Date()
            onCapture(Photograph(data: sampleData, record: record, differences: []), points, fixture, aspect)
        } else {
            camera.shoot { result in
                switch result {
                case .success(let photograph): onCapture(photograph, points, fixture, aspect)
                case .failure(let issue): error = issue.localizedDescription
                }
            }
        }
    }
}
