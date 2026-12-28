import SwiftUI
import UIKit

/// The review as it grows: the marks on one side, the finished text on the other.
struct ReviewPanel: View {
    enum Page: String, CaseIterable { case marks = "Marks", text = "Review" }

    var paper: Paper
    var model: ReaderModel
    /// Goes to a mark on the page. Nil once the paper is deleted.
    var onShow: ((Mark.ID) -> Void)?
    @State private var page = ReviewPanel.firstPage
    @State private var exports = false
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        VStack(spacing: 0) {
            Picker("Show", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 8)

            switch page {
            case .marks: MarkList(paper: paper, model: model, onShow: onShow)
            case .text: ReviewText(paper: paper, onShow: onShow)
            }
        }
        .frame(maxWidth: onShow == nil ? 760 : .infinity)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // On iPad the button above the page stays in sight.
            if width == .compact || onShow == nil { share }
        }
        .sheet(isPresented: $exports) { ExportSheet(paper: paper) }
        .tint(.action)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color(.systemGroupedBackground))
    }

    private var share: some View {
        Button { exports = true } label: {
            Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
        }
        .buttonStyle(InkButtonStyle(fill: .action))
        .disabled(!paper.hasReview)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private static var firstPage: Page {
        #if DEBUG
        if Demo.isOn { return .text }
        #endif
        return .marks
    }
}

private struct MarkList: View {
    var paper: Paper
    var model: ReaderModel
    var onShow: ((Mark.ID) -> Void)?
    @Environment(Library.self) private var library

    var body: some View {
        List {
            ForEach(Mark.Kind.allCases) { kind in
                let marks = paper.marks(kind)
                if !marks.isEmpty {
                    Section {
                        ForEach(marks) { mark in
                            Button { onShow?(mark.id) } label: { MarkRow(mark: mark, numbering: paper.numbering) }
                                .buttonStyle(.plain)
                                .disabled(onShow == nil)
                                .listRowBackground(Color(.secondarySystemGroupedBackground))
                        }
                        .onDelete { offsets in offsets.map { marks[$0].id }.forEach(model.remove) }
                        .onMove { source, destination in
                            library.change(paper.id) { $0.move(kind, from: source, to: destination) }
                        }
                    } header: {
                        HStack(spacing: 8) {
                            KindTag(kind: kind)
                            Text(kind.pluralName).font(.headline).foregroundStyle(Color.primary)
                            Spacer()
                            Text("\(marks.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                        .textCase(nil)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .overlay {
            if paper.marks.isEmpty {
                ContentUnavailableView(
                    "No marks yet",
                    systemImage: "pencil.and.scribble",
                    description: Text("Everything you mark in the paper is listed here with its section and line.")
                )
            }
        }
    }
}

private struct MarkRow: View {
    var mark: Mark
    var numbering: LineNumbering

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(mark.place.citation(numbering).capitalizedFirst)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(mark.kind.color)
                if mark.isForCommittee {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Only for the committee")
                }
            }
            if mark.kind == .typo {
                Text(ReviewWriter.correction(quote: mark.quote, comment: mark.comment).capitalizedFirst)
            } else {
                if !mark.quote.isEmpty {
                    Text(mark.quote)
                        .font(.subheadline)
                        .fontDesign(.serif)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if mark.hasComment {
                    Text(mark.comment)
                } else {
                    Label("Needs a comment", systemImage: "square.and.pencil")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 3)
        .contentShape(.rect)
    }
}

// MARK: The text

private struct ReviewText: View {
    var paper: Paper
    var onShow: ((Mark.ID) -> Void)?
    @Environment(Library.self) private var library
    @State private var copied: UUID?
    @State private var editsForm = false
    @State private var asksAboutFile = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                field(
                    "Summary", prompt: "What does the paper claim, and what does it show?",
                    text: binding(\.summary), lines: 4...14
                )
                field(
                    "Only for the committee", prompt: "Anything the authors should not read",
                    text: binding(\.committeeNote), lines: 2...8
                )
                checks
                form
                finish
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .confirmationDialog("Delete the paper?", isPresented: $asksAboutFile, titleVisibility: .visible) {
            Button("Delete the paper, keep my review", role: .destructive) { library.removeFile(of: paper.id) }
            Button("Keep both", role: .cancel) {}
        } message: {
            Text("Many venues ask reviewers to destroy their copy once the review is in.")
        }
        .sheet(isPresented: $editsForm) { FormEditor(form: paper.form) { form in library.change(paper.id) { $0.form = form } } }
    }

    private func binding(_ path: WritableKeyPath<Paper, String> & Sendable) -> Binding<String> {
        Binding(
            get: { library.paper(paper.id)?[keyPath: path] ?? "" },
            set: { text in library.change(paper.id) { $0[keyPath: path] = text } }
        )
    }

    private func field(_ title: String, prompt: String, text: Binding<String>, lines: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            TextField(prompt, text: text, axis: .vertical)
                .lineLimit(lines)
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
        }
    }

    // MARK: Checks

    @ViewBuilder
    private var checks: some View {
        let reminders = ReviewWriter.reminders(for: paper)
        let findings = ToneCheck.findings(in: paper)
        if !reminders.isEmpty || !findings.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Before you send it").font(.headline)
                ForEach(reminders, id: \.self) { reminder in
                    HStack(alignment: .firstTextBaseline) {
                        Text(reminder.text).font(.subheadline)
                        Spacer(minLength: 8)
                        if let mark = reminder.marks.first, let onShow {
                            Button("Show") { onShow(mark) }.font(.subheadline.weight(.semibold))
                        }
                    }
                }
                ForEach(findings) { finding in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("“\(finding.phrase)” sounds like Reviewer 2").font(.subheadline.weight(.semibold))
                        Text(finding.advice).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: The form

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Paste into the form").font(.headline)
                Spacer()
                Menu {
                    ForEach(ReviewForm.presets, id: \.name) { preset in
                        Button(preset.name) { library.change(paper.id) { $0.form = preset } }
                    }
                    Divider()
                    Button("Edit boxes…", systemImage: "slider.horizontal.3") { editsForm = true }
                } label: {
                    HStack(spacing: 4) {
                        Text(paper.form.name)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            ForEach(paper.form.boxes) { box in
                let text = ReviewWriter.text(for: box, of: paper)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(box.title).font(.subheadline.weight(.semibold))
                        Spacer(minLength: 12)
                        Button(copied == box.id ? "Copied" : "Copy") { copy(text, from: box) }
                            .font(.subheadline.weight(.semibold))
                            .disabled(text.isEmpty)
                            .contentTransition(.opacity)
                    }
                    Text(text.isEmpty ? "Nothing here yet" : text)
                        .font(.subheadline)
                        .foregroundStyle(text.isEmpty ? .tertiary : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 14))
            }
        }
        .sensoryFeedback(.success, trigger: copied) { _, new in new != nil }
    }

    private func copy(_ text: String, from box: ReviewForm.Box) {
        UIPasteboard.general.string = text
        copied = box.id
        Task {
            try? await Task.sleep(for: .seconds(2))
            if copied == box.id { copied = nil }
        }
    }

    // MARK: Finishing

    @ViewBuilder
    private var finish: some View {
        if paper.sent == nil {
            Button("I’ve sent this review") {
                library.change(paper.id) { $0.sent = .now }
                asksAboutFile = true
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let sent = paper.sent {
                    Text("Sent on \(sent.formatted(date: .long, time: .omitted))").foregroundStyle(.secondary)
                }
                if paper.hasFile {
                    Button("Delete the paper, keep my review", role: .destructive) { asksAboutFile = true }
                }
                Button("Put it back on the desk") { library.change(paper.id) { $0.sent = nil } }
            }
            .font(.subheadline.weight(.medium))
        }
    }
}
