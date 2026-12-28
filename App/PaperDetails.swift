import SwiftUI

struct PaperDetails: View {
    let paper: Paper
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var venue: String
    @State private var hasDue: Bool
    @State private var due: Date

    init(paper: Paper) {
        self.paper = paper
        _title = State(initialValue: paper.title)
        _venue = State(initialValue: paper.venue)
        _hasDue = State(initialValue: paper.due != nil)
        _due = State(initialValue: paper.due ?? Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Title") { TextField("Title", text: $title, axis: .vertical) }
                Section("Venue") { TextField("Conference or journal", text: $venue) }
                Section {
                    Toggle("Due date", isOn: $hasDue.animation())
                    if hasDue { DatePicker("Due", selection: $due, displayedComponents: .date) }
                }
            }
            .navigationTitle("Paper")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        library.change(paper.id) {
                            $0.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                            $0.venue = venue.trimmingCharacters(in: .whitespacesAndNewlines)
                            $0.due = hasDue ? due : nil
                        }
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .tint(.action)
        .presentationDetents([.medium, .large])
    }
}
