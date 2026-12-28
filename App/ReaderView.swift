import SwiftUI

/// A paper being reviewed: the pages, the pens and the review growing beside them.
struct ReaderView: View {
    let library: Library
    let id: Paper.ID
    @State private var model: ReaderModel
    @State private var showsReview = false
    @State private var exports = false
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.colorScheme) private var scheme

    init(library: Library, id: Paper.ID) {
        self.library = library
        self.id = id
        _model = State(initialValue: ReaderModel(id: id, library: library))
    }

    var body: some View {
        if let paper = library.paper(id) {
            Group {
                if paper.hasFile {
                    pages(paper)
                } else {
                    ReviewPanel(paper: paper, model: model, onShow: nil)
                }
            }
            .navigationTitle(paper.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(paper.hasFile ? .dark : nil, for: .navigationBar)
            .toolbarBackground(paper.hasFile ? Desk.color(in: scheme) : Color(.systemGroupedBackground), for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        }
    }

    private func pages(_ paper: Paper) -> some View {
        ZStack {
            page(paper)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 10) {
                        if let hint { HintLabel(text: hint) }
                        PenTray(model: model)
                    }
                    .padding(.bottom, 10)
                }
                // Only the comment makes room for the keyboard.
                .ignoresSafeArea(.keyboard)
            NoteCardPlacement(model: model, paper: paper)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                    .disabled(!model.canUndo)
                    .keyboardShortcut("z")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button { exports = true } label: { shareLabel }
                    .buttonStyle(.glassProminent)
                    .tint(.white)
                    .disabled(!paper.hasReview)
                    .keyboardShortcut("e")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsReview.toggle() } label: {
                    Label("Review", systemImage: "text.page")
                        .labelStyle(.titleAndIcon)
                }
                .keyboardShortcut("r")
            }
        }
        .inspector(isPresented: $showsReview) {
            ReviewPanel(paper: paper, model: model, onShow: show)
                .inspectorColumnWidth(min: 340, ideal: 400, max: 480)
        }
        .sheet(isPresented: $exports) { ExportSheet(paper: paper) }
        .task {
            await model.load()
            #if DEBUG
            await Demo.tour(model, showsReview: $showsReview, exports: $exports)
            #endif
        }
    }

    /// Not a Label: a toolbar would drop its title, and this one should be easy to find.
    private var shareLabel: some View {
        HStack(spacing: 6) {
            Image(systemName: "square.and.arrow.up")
            if width == .regular { Text("Share") }
        }
        .fontWeight(.semibold)
        .foregroundStyle(Desk.color(in: .light))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Share")
    }

    private func page(_ paper: Paper) -> some View {
        ZStack {
            Desk.color.ignoresSafeArea()
            if let document = model.document {
                PaperView(
                    model: model,
                    document: document,
                    marks: paper.marks,
                    openMark: model.openMark,
                    pen: model.activePen,
                    fingerDraws: model.fingerDraws,
                    jump: model.jump
                )
                // Not under the review panel, so the page shrinks to fit beside it.
                .ignoresSafeArea(edges: [.top, .bottom])
            } else {
                ProgressView().tint(.white)
            }
        }
    }

    private var hint: String? {
        guard model.marks.isEmpty, model.document != nil else { return nil }
        if model.hasSeenPencil { return "Underline, circle or draw down the margin" }
        if model.pen != nil { return "Tap a word or swipe along a few. Swipe down the margin for whole lines." }
        return UIDevice.current.userInterfaceIdiom == .pad
            ? "Pick up a pen, or just start writing with Apple Pencil"
            : "Pick up a pen to mark the paper"
    }

    private func show(_ mark: Mark.ID) {
        if width == .compact {
            showsReview = false
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                model.show(mark)
            }
        } else {
            model.show(mark)
        }
    }
}

private struct HintLabel: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 20)
    }
}
