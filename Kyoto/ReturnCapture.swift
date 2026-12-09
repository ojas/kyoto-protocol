import SwiftUI

struct ReturnCapture: View {
    let project: Project
    let original: CGImage
    let store: ProjectStore
    let finished: (Project) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var camera = Camera()
    @State private var opacity = 0.4
    @State private var photo: Photograph?
    @State private var image: CGImage?
    @State private var conditions = ""
    @State private var observation = ""
    @State private var handoff = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Eyebrow("Return visit"); Spacer(); Button("Cancel") { dismiss() } }
            Text(photo == nil ? "Align the viewpoint" : "Installed · photograph").font(.system(.title, design: .serif))
            if let photo, let image {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxHeight: 290)
                        Text(photo.record.date.formatted())
                        Text(photo.differences.isEmpty ? "Recorded settings matched" : "Settings mismatch · " + photo.differences.joined(separator: " · "))
                            .foregroundStyle(Field.amber)
                        FieldInput(title: "Weather and ambient changes", text: $conditions)
                        FieldInput(title: "Route observation and trial decision", text: $observation)
                        FieldInput(title: "Fixture model, aiming, shielding and schedule", text: $handoff)
                    }
                }
                HStack {
                    Button("Retake") { self.photo = nil; self.image = nil; start() }.buttonStyle(FieldButton())
                    Button("Save visit") {
                        do {
                            finished(try store.addVisit(to: project, data: photo.data, record: photo.record,
                                differences: photo.differences, conditions: conditions, observation: observation, handoff: handoff))
                        } catch { self.error = error.localizedDescription }
                    }.buttonStyle(FieldButton(primary: true))
                }
            } else {
                if !project.viewpoint.isEmpty { Text(project.viewpoint).font(.subheadline) }
                if let frame = camera.frame {
                    PhotoSurface(image: frame.image) { size in
                        Image(decorative: original, scale: 1).resizable().scaledToFill()
                            .frame(width: size.width, height: size.height).clipped().opacity(opacity)
                    }
                } else { Spacer() }
                Text(camera.status).font(.subheadline)
                if camera.denied { Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!) }
                Text("Original ghost").font(.caption)
                Slider(value: $opacity, in: 0...0.85).accessibilityLabel("Original ghost opacity")
                Button { capture() } label: { Label("Photograph installation", systemImage: "camera") }
                    .buttonStyle(FieldButton(primary: true)).disabled(camera.busy || !camera.ready || camera.frame == nil)
            }
        }.padding(16).foregroundStyle(Field.ink).tint(Field.amber)
            .background(Field.background.ignoresSafeArea()).onAppear { start() }.onDisappear { camera.stop() }
            .onChange(of: phase) { _, p in
                if p == .background { camera.stop() }
                if p == .active, photo == nil, camera.frame == nil { start() }
            }
            .alert("Return visit issue", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") {}
            } message: { Text(error ?? "") }
    }

    private func start() { camera.start(front: project.original.front, matching: project.original) }

    private func capture() {
        camera.shoot { result in
            do {
                let shot = try result.get()
                image = try Photos.preview(shot.data)
                photo = shot
                camera.stop()
            } catch { self.error = error.localizedDescription }
        }
    }
}
