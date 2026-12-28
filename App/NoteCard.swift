import SwiftUI

/// The comment for one mark. It floats next to the mark and never covers it when there is room.
struct NoteCard: View {
    var model: ReaderModel
    var mark: Mark
    var numbering: LineNumbering
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(Mark.Kind.allCases) { kind in
                    Button { model.setKind(kind, of: mark.id) } label: {
                        KindTag(kind: kind, size: 24)
                            .opacity(kind == mark.kind ? 1 : 0.35)
                            .overlay {
                                if kind == mark.kind {
                                    Circle().strokeBorder(kind.color, lineWidth: 1.5).padding(-3)
                                }
                            }
                            .frame(width: 34, height: 34)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind.name)
                    .accessibilityAddTraits(kind == mark.kind ? .isSelected : [])
                }
                Spacer()
                Menu {
                    Toggle("Only for the committee", systemImage: "lock", isOn: Binding(
                        get: { mark.isForCommittee },
                        set: { isOn in model.edit(mark.id) { $0.isForCommittee = isOn } }
                    ))
                    Button("Delete mark", systemImage: "trash", role: .destructive) { model.remove(mark.id) }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 34, height: 34)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More")
                Button { model.open(nil) } label: {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color(.systemBackground))
                        .frame(width: 34, height: 34)
                        .background(.primary, in: .circle)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityLabel("Done")
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(mark.place.citation(numbering).capitalizedFirst)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(mark.kind.color)
                if !mark.quote.isEmpty {
                    Text(mark.quote)
                        .font(.subheadline)
                        .fontDesign(.serif)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            TextField(mark.kind.prompt, text: Binding(
                get: { mark.comment },
                set: { text in model.edit(mark.id) { $0.comment = text } }
            ), axis: .vertical)
                .lineLimit(mark.kind == .typo ? 1...3 : 2...7)
                .focused($isWriting)
                .textFieldStyle(.plain)
                .submitLabel(.return)

            if mark.isForCommittee {
                Label("Only for the committee", systemImage: "lock.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(.systemBackground), in: .rect(cornerRadius: 22))
        .contentShape(.rect(cornerRadius: 22))
        .tint(.action)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
        .task(id: mark.id) {
            isWriting = false
            guard model.wantsKeyboard else { return }
            try? await Task.sleep(for: .milliseconds(150))
            isWriting = true
        }
    }
}

/// Places the card below the mark, or above it when there is no room below.
struct NoteCardPlacement: View {
    var model: ReaderModel
    var paper: Paper
    @State private var cardHeight: CGFloat = 200
    /// Room for the handles at both ends of a mark.
    private let gap: CGFloat = 26

    var body: some View {
        GeometryReader { proxy in
            if let mark = paper.marks.first(where: { $0.id == model.openMark }), let anchor = model.anchor {
                let space = proxy.frame(in: .global)
                let width = min(380, space.width - 24)
                let below = anchor.maxY - space.minY + gap
                let above = anchor.minY - space.minY - cardHeight - gap
                let lowest = max(space.height - cardHeight - 12, 12)
                let y = below <= lowest ? max(below, 12) : (above >= 12 ? min(above, lowest) : lowest)
                let x = min(max(anchor.midX - space.minX - width / 2, 12), space.width - width - 12)

                NoteCard(model: model, mark: mark, numbering: paper.numbering)
                    .frame(width: width)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { cardHeight = $0 }
                    .offset(x: x, y: y)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.snappy(duration: 0.2), value: model.openMark)
    }
}

extension String {
    var capitalizedFirst: String { self.prefix(1).uppercased() + self.dropFirst() }
}
