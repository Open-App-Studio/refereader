import QuickLook
import SwiftUI

/// Sends the review to someone else, as a marked copy of the paper or as text.
struct ExportSheet: View {
    var paper: Paper
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var options = MarkedPDF.Options()
    @State private var file: URL?
    @State private var hasFailed = false
    @State private var previewed: URL?

    var body: some View {
        NavigationStack {
            Form {
                if paper.hasFile, !paper.marks.isEmpty {
                    Section {
                        share
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    } footer: {
                        Text(footer).frame(maxWidth: .infinity).multilineTextAlignment(.center)
                    }
                }
                Section {
                    ShareLink(item: ReviewWriter.fullText(of: paper, includesCommittee: options.includesCommittee)) {
                        Label("Share as text", systemImage: "text.alignleft")
                    }
                }
                Section {
                    if paper.hasFile, !paper.marks.isEmpty {
                        Toggle("List of comments at the end of the PDF", isOn: $options.listsComments)
                    }
                    Toggle("Notes for the committee", isOn: $options.includesCommittee)
                } header: {
                    Text("Include")
                } footer: {
                    Text("Leave the committee’s notes out if the authors may see what you share.")
                }
            }
            .navigationTitle("Share the review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", role: .close) { dismiss() } }
            }
        }
        .tint(.action)
        .presentationDetents([.medium, .large])
        .presentationBackground(Color(.systemGroupedBackground))
        .quickLookPreview($previewed)
        .task(id: options) {
            guard paper.hasFile, !paper.marks.isEmpty else { return }
            file = nil
            hasFailed = false
            file = await library.exportMarked(paper.id, options: options)
            hasFailed = file == nil && !Task.isCancelled
        }
    }

    @ViewBuilder
    private var share: some View {
        if let file {
            VStack(spacing: 6) {
                ShareLink(item: file, preview: SharePreview(file.lastPathComponent)) {
                    Label("Share marked PDF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(InkButtonStyle(fill: .action))
                Button("Preview") { previewed = file }
                    .font(.body.weight(.semibold))
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
            }
        } else if hasFailed {
            Text("The PDF could not be written. Check that this device has free space, then try again.")
                .foregroundStyle(.secondary)
        } else {
            ProgressView().frame(height: 50)
        }
    }

    private var footer: String {
        let empty = paper.marks.count(where: { !$0.isFinished && !$0.isForCommittee })
        let confidential = "Submissions are confidential, so check who may see this paper."
        guard empty > 0 else { return confidential }
        return "\(empty == 1 ? "1 mark" : "\(empty) marks") without a comment will only be highlighted. \(confidential)"
    }
}
