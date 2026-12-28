import SwiftUI

/// Matches the app's boxes to the ones a venue asks for.
struct FormEditor: View {
    @State var form: ReviewForm
    var onSave: (ReviewForm) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($form.boxes) { $box in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Name of the box", text: $box.title).font(.headline)
                            Menu {
                                ForEach(ReviewForm.Part.allCases) { part in
                                    Toggle(part.name, isOn: Binding(
                                        get: { box.parts.contains(part) },
                                        set: { isOn in
                                            if isOn { box.parts.insert(part) } else { box.parts.remove(part) }
                                        }
                                    ))
                                }
                            } label: {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(contents(of: box)).multilineTextAlignment(.leading)
                                    Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                                }
                                .font(.subheadline)
                            }
                            .menuActionDismissBehavior(.disabled)
                            if box.isForCommittee, box.parts.count > 1 {
                                Text("Committee notes share this box. Check that the authors can’t see it.")
                                    .font(.footnote)
                                    .foregroundStyle(Mark.Kind.major.color)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { form.boxes.remove(atOffsets: $0) }
                    .onMove { form.boxes.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add a box", systemImage: "plus") {
                        form.boxes.append(.init(title: "New box", parts: []))
                    }
                } footer: {
                    if !form.leftOut.isEmpty {
                        Text("Not in any box: \(form.leftOut.map { $0.name.lowercased() }.formatted()).")
                    }
                }
            }
            .navigationTitle("Boxes in the form")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", role: .confirm) {
                        form.name = "My form"
                        onSave(form)
                        dismiss()
                    }
                }
            }
        }
        .tint(.action)
    }

    private func contents(of box: ReviewForm.Box) -> String {
        let names = ReviewForm.Part.allCases.filter(box.parts.contains).map(\.name)
        return names.isEmpty ? "Choose what goes here" : names.formatted()
    }
}
