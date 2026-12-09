import SwiftUI

@main
struct KyotoApp: App {
    var body: some Scene {
        WindowGroup { Home().preferredColorScheme(.dark).tint(Field.amber) }
    }
}

struct OpenStudy: Identifiable {
    let project: Project
    let image: CGImage
    var id: UUID { project.id }
}

struct Home: View {
    let store = ProjectStore()
    @State private var study: OpenStudy?
    @State private var library = false
    @State private var studies = [Project]()
    @State private var error: String?
    var body: some View {
        Group {
            if let study {
                Editor(initial: study.project, original: study.image, store: store) { self.study = nil }
                    .id(study.id)
            } else {
                Scan(paused: library, onLibrary: {
                    do { studies = try store.list(); library = true } catch { self.error = error.localizedDescription }
                }) { photo, sources, fixture, previewAspect in
                    do {
                        let image = try Photos.preview(photo.data)
                        let stillAspect = Double(image.width) / Double(image.height)
                        let points = sources.map { $0.inStill(previewAspect: previewAspect, stillAspect: stillAspect) }
                        let project = Project(original: photo.record, sources: points,
                            fixture: fixture.inStill(previewAspect: previewAspect, stillAspect: stillAspect))
                        try store.create(project, original: photo.data)
                        study = OpenStudy(project: project, image: image)
                    } catch { self.error = error.localizedDescription }
                }
            }
        }
        .foregroundStyle(Field.ink).background(Field.background.ignoresSafeArea())
        .sheet(isPresented: $library) {
            NavigationStack {
                List(studies) { project in
                    Button {
                        do {
                            let image = try Photos.preview(store.photo(project))
                            study = OpenStudy(project: project, image: image)
                            library = false
                        } catch { library = false; self.error = error.localizedDescription }
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(project.title).foregroundStyle(Field.ink)
                            Text(project.original.date.formatted()).font(.caption).foregroundStyle(Field.quiet)
                            if project.visit != nil { Text("Installed · photograph").font(.caption) }
                        }.padding(.vertical, 5)
                    }
                }.overlay {
                    if studies.isEmpty { ContentUnavailableView("No saved studies", systemImage: "folder",
                        description: Text("Capture a scene to start a local project.")) }
                }.navigationTitle("Saved projects").toolbar {
                    Button("Done") { library = false }
                }
            }.tint(Field.amber)
        }
        .alert("Project issue", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") {}
        } message: { Text(error ?? "") }
    }
}
