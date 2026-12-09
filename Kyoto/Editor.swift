import SwiftUI

private enum Tab: String, CaseIterable { case proposal = "Proposal", notes = "Field notes", visit = "Return visit" }
private enum Pin: String, CaseIterable { case fixture = "Fixture", visibility = "Visibility", spill = "Spill" }
private struct RenderKey: Equatable { var fixture: Spot; var adjustment: Adjustment }
private struct Export: Identifiable { let url: URL; let id = UUID() }

struct Editor: View {
    let original: CGImage
    let store: ProjectStore
    let close: () -> Void
    @State private var project: Project
    @State private var analysis: FrameAnalysis
    @State private var proposed: CGImage?
    @State private var installed: CGImage?
    @State private var tab: Tab = .proposal
    @State private var pin: Pin = .fixture
    @State private var divider = 0.46
    @State private var visit = false
    @State private var export: Export?
    @State private var temporaryFolder: URL?
    @State private var error: String?

    init(initial: Project, original: CGImage, store: ProjectStore, close: @escaping () -> Void) {
        self.original = original; self.store = store; self.close = close
        _project = State(initialValue: initial)
        _analysis = State(initialValue: FrameAnalysis(original))
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow("Kyoto Protocol / study")
                    Text(project.title).font(.system(.title, design: .serif))
                }
                Spacer()
                Button("Save & close") { perform { try store.save(project); close() } }
                    .font(.subheadline.weight(.medium))
            }
            Picker("Study section", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch tab {
                    case .proposal: proposal
                    case .notes: fieldNotes
                    case .visit: visitInfo
                    }
                }.padding(.vertical, 6)
            }.scrollDismissesKeyboard(.interactively)
            if tab == .proposal {
                Button { share() } label: { Label("Export proposal PDF", systemImage: "square.and.arrow.up") }
                    .buttonStyle(FieldButton(primary: true))
            }
        }.padding(.horizontal, 16).padding(.vertical, 8)
        .task(id: RenderKey(fixture: project.fixture, adjustment: project.adjustment)) {
            let fixture = project.fixture, adjustment = project.adjustment, source = original
            do {
                // Coalesce fast slider events; a canceled job never publishes stale pixels.
                try await Task.sleep(for: .milliseconds(28))
                let image = try await Task.detached(priority: .userInitiated) {
                    try Renderer.proposed(source, fixture: fixture, adjustment: adjustment)
                }.value
                try Task.checkCancellation()
                proposed = image
            } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
        .task(id: project.visit?.file) {
            if project.visit != nil { perform { installed = try Photos.preview(store.photo(project, installed: true)) } }
        }
        .sheet(item: $export, onDismiss: {
            if let folder = temporaryFolder { try? FileManager.default.removeItem(at: folder); temporaryFolder = nil }
        }) { ShareSheet(url: $0.url) }
        .fullScreenCover(isPresented: $visit) {
            ReturnCapture(project: project, original: original, store: store) { updated in
                project = updated; visit = false
            }.preferredColorScheme(.dark)
        }
        .alert("Study issue", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }

    private var proposal: some View {
        Group {
            HStack {
                Text(project.originalLabel)
                Spacer()
                Text("Proposed · simulation").foregroundStyle(Field.amber)
            }.font(.caption.weight(.medium))
            PhotoSurface(image: original) { size in
                if let proposed {
                    Image(decorative: proposed, scale: 1).resizable()
                        .mask(alignment: .trailing) { Rectangle().frame(width: size.width*(1-divider)) }
                }
                Color.clear.contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { at in
                    project.fixture = location(at, in: size)
                }
                Marker(label: "1").position(x: project.fixture.x*size.width, y: project.fixture.y*size.height)
                    .allowsHitTesting(false)
                ZStack {
                    Rectangle().fill(Field.ink).frame(width: 1.5)
                    Image(systemName: "arrow.left.and.right").font(.caption.bold()).padding(6)
                        .foregroundStyle(Field.background).background(Field.ink, in: Capsule())
                }.frame(width: 44, height: size.height).contentShape(Rectangle())
                    .position(x: divider*size.width, y: size.height/2)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("photoSurface")).onChanged {
                        divider = min(1, max(0, $0.location.x/size.width))
                    })
                    .accessibilityLabel("Comparison divider")
                    .accessibilityAdjustableAction { direction in divider = min(1, max(0, divider + (direction == .increment ? 0.1 : -0.1))) }
            }
                .frame(height: 330).clipShape(RoundedRectangle(cornerRadius: 12))
            Text("Tap the fixture to edit. Drag the divider to compare.").font(.caption).foregroundStyle(Field.quiet)
            if !project.sources.isEmpty {
                HStack {
                    ForEach(project.sources.indices, id: \.self) { i in
                        Button("Use source \(i == 0 ? "A" : "B")") { project.fixture = project.sources[i] }
                            .buttonStyle(.bordered)
                    }
                }.font(.caption)
            }
            control("Warmth", value: $project.adjustment.warmth, range: -1...1)
            control("Intensity", value: $project.adjustment.intensity, range: -1...1)
            control("Spill reduction", value: $project.adjustment.spill, range: 0...1)
            FieldInput(title: "Fixture change", text: $project.change)
            FieldInput(title: "Operating schedule", text: $project.schedule)
        }
    }

    private func control(_ name: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 2) {
            HStack {
                Text(name).font(.subheadline)
                Spacer()
                Text(value.wrappedValue, format: .percent.precision(.fractionLength(0))).font(.caption.monospacedDigit())
                    .foregroundStyle(Field.quiet)
            }
            Slider(value: value, in: range, step: 0.01).accessibilityLabel(name)
        }
    }

    private var fieldNotes: some View {
        Group {
            Eyebrow(project.originalLabel)
            PhotoSurface(image: original) { size in
                Color.clear.contentShape(Rectangle()).onTapGesture(coordinateSpace: .local) { xy in
                    let spot = location(xy, in: size)
                    switch pin {
                    case .fixture: project.fixture = spot
                    case .visibility: project.visibility = spot
                    case .spill: project.spillArea = spot
                    }
                }
                ForEach(project.sources.indices, id: \.self) { i in
                    mark(i == 0 ? "A" : "B", project.sources[i], size)
                }
                mark("1", project.fixture, size)
                if let spot = project.visibility { mark("V", spot, size) }
                if let spot = project.spillArea { mark("S", spot, size) }
            }.frame(height: 265).clipShape(RoundedRectangle(cornerRadius: 12))
            Picker("Area to mark", selection: $pin) {
                ForEach(Pin.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Text("Tap the original to mark \(pin.rawValue.lowercased()).").font(.caption).foregroundStyle(Field.quiet)
            if !project.sources.isEmpty {
                Eyebrow("Captured comparison")
                Text(analysis.comparison(project.sources))
            }
            FieldInput(title: "Viewpoint for the return visit", text: $project.viewpoint)
            FieldInput(title: "Required visibility task", text: $project.task)
            FieldInput(title: "Spill observation to check", text: $project.spillNote)
            DisclosureGroup("Capture record") {
                VStack(alignment: .leading, spacing: 7) {
                    Text(project.original.date.formatted())
                    Text(project.original.summary)
                    if !project.original.synthetic {
                        Text("WB gains (R/G/B) " + project.original.gains.map { String(format: "%.2f", $0) }.joined(separator: " / "))
                        if let zoom = project.original.zoom, let aperture = project.original.aperture {
                            Text("Zoom \(zoom.formatted())× · Aperture ƒ/\(aperture.formatted(.number.precision(.fractionLength(1))))")
                        }
                        Text("Focus \(project.original.focus.formatted()) · \(project.original.width) × \(project.original.height)")
                    }
                    Text(project.original.reference)
                }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func mark(_ label: String, _ point: Spot, _ size: CGSize) -> some View {
        Marker(label: label).position(x: point.x*size.width, y: point.y*size.height).allowsHitTesting(false)
    }

    @ViewBuilder private var visitInfo: some View {
        if let record = project.visit {
            Eyebrow("Installed · photograph")
            Text(record.record.date.formatted(date: .long, time: .shortened)).font(.headline)
            if let installed {
                Image(decorative: installed, scale: 1).resizable().scaledToFit().frame(maxHeight: 350)
            }
            Text(record.mismatches.isEmpty ? "Recorded settings matched" : "Settings mismatch · " + record.mismatches.joined(separator: " · "))
                .foregroundStyle(Field.amber)
            Text(record.record.summary).font(.caption)
            FieldInput(title: "Weather and ambient changes", text: visitText(\.conditions))
            FieldInput(title: "Route observation and trial decision", text: visitText(\.observation))
            FieldInput(title: "Fixture model, aiming, shielding and schedule", text: visitText(\.handoff))
        } else {
            Eyebrow("Return visit")
            Text("Match the original viewpoint").font(.system(.title2, design: .serif))
            Text(project.original.synthetic
                 ? "This study uses the synthetic courtyard. Start a live camera study to record an installation."
                 : "Stand where you took the original photograph. Overlay its outline on the live view, then photograph the installed fixture.")
                .foregroundStyle(Field.quiet)
            if !project.viewpoint.isEmpty { Text(project.viewpoint) }
            if !project.original.synthetic {
                Button { perform { try store.save(project); visit = true } } label: {
                    Label("Align return photograph", systemImage: "camera.viewfinder")
                }.buttonStyle(FieldButton(primary: true))
            }
        }
    }

    private func visitText(_ key: WritableKeyPath<Visit, String>) -> Binding<String> {
        Binding(get: { project.visit?[keyPath: key] ?? "" }, set: { project.visit?[keyPath: key] = $0 })
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { self.error = error.localizedDescription }
    }

    private func share() {
        perform {
            try store.save(project)
            let image = try Renderer.proposed(original, fixture: project.fixture, adjustment: project.adjustment)
            let url = try ProposalPDF.make(project: project, original: original, proposed: image)
            temporaryFolder = url.deletingLastPathComponent()
            export = Export(url: url)
        }
    }
}
