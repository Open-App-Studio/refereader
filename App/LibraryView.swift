import SwiftUI
import UniformTypeIdentifiers

/// The desk: papers waiting for a review, and the reviews already sent.
struct LibraryView: View {
    @Environment(Library.self) private var library
    @State private var path: [Paper.ID] = []
    @State private var choosesFile = false
    @State private var showsAbout = false
    @State private var editing: Paper?
    @State private var removing: Paper?

    @Environment(\.horizontalSizeClass) private var width

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: width == .regular ? 210 : 150, maximum: 260), spacing: 30, alignment: .top)]
    }

    var body: some View {
        @Bindable var library = library
        NavigationStack(path: $path) {
            ZStack {
                Desk.color.ignoresSafeArea()
                if library.papers.isEmpty {
                    EmptyDesk(isAdding: library.isAdding, choose: { choosesFile = true }, trySample: addSample)
                        .environment(\.colorScheme, .dark)
                } else {
                    papers.environment(\.colorScheme, .dark)
                }
            }
            .navigationDestination(for: Paper.ID.self) { ReaderView(library: library, id: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("About", systemImage: "info") { showsAbout = true }
                }
                if !library.papers.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Add a paper", systemImage: "plus") { choosesFile = true }
                            .keyboardShortcut("n")
                    }
                }
            }
        }
        .fileImporter(isPresented: $choosesFile, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result { add(url) }
        }
        .dropDestination(for: DroppedPDF.self) { files, _ in
            files.forEach { add($0.url) }
            return !files.isEmpty
        }
        .onOpenURL { add($0) }
        .sheet(item: $editing) { PaperDetails(paper: $0) }
        .sheet(isPresented: $showsAbout) { AboutView() }
        #if DEBUG
        .task {
            if Demo.isOn, let id = await Demo.fill(library) { path = [id] }
        }
        #endif
        .alert(isPresented: $library.problem.isPresent, error: library.problem) { _ in
            Button("OK") {}
        } message: { Text($0.recoverySuggestion ?? "") }
        .alert("Delete the paper and its review?", isPresented: $removing.isPresent, presenting: removing) { paper in
            Button("Delete", role: .destructive) { library.remove(paper.id) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("“\($0.title)” can’t be brought back.") }
    }

    private var papers: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                if !library.open.isEmpty { shelf("To review", library.open) }
                if !library.sent.isEmpty { shelf("Sent", library.sent) }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func shelf(_ title: String, _ papers: [Paper]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(title)
                .font(.largeTitle.weight(.semibold))
                .fontDesign(.serif)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 32) {
                ForEach(papers) { paper in
                    Button { path = [paper.id] } label: { PaperCover(paper: paper) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Title, venue and due date", systemImage: "calendar") { editing = paper }
                            Button("Delete", systemImage: "trash", role: .destructive) { removing = paper }
                        }
                }
            }
        }
        .foregroundStyle(.white)
    }

    private func add(_ url: URL) {
        Task {
            if let id = await library.add(url) { path = [id] }
        }
    }

    private func addSample() {
        guard let url = Bundle.main.url(forResource: "Sample", withExtension: "pdf") else { return }
        Task {
            if let id = await library.add(url, venue: "Sample paper") { path = [id] }
        }
    }
}

private struct EmptyDesk: View {
    var isAdding: Bool
    var choose: () -> Void
    var trySample: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 30) {
                HStack(spacing: -4) {
                    ForEach(Mark.Kind.allCases) { PenDrawing(kind: $0).frame(width: 34, height: 74) }
                }
                .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 12) {
                    Text("Mark the paper.\nThe review writes itself down.")
                        .font(.largeTitle.weight(.semibold))
                        .fontDesign(.serif)
                    Text("Every mark remembers its section and line, and lands in the right box of the review form.")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.78))
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 14) {
                    Button("Choose a paper", action: choose)
                        .buttonStyle(InkButtonStyle(fill: .white, label: Desk.color))
                    Button("Try it on a sample paper", action: trySample)
                        .font(.body.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .disabled(isAdding)
                Text("Papers stay on this device. The app has no account, no AI and never goes online.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 520)
            .padding(28)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// A PDF dropped onto the desk, copied out of the drag before it ends.
private struct DroppedPDF: Transferable {
    var url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .pdf) { received in
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: copy)
            return DroppedPDF(url: copy)
        }
    }
}

extension Optional {
    /// Lets an alert that shows an optional clear it when it closes.
    var isPresent: Bool {
        get { self != nil }
        set { if !newValue { self = nil } }
    }
}
