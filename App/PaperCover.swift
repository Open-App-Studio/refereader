import PDFKit
import SwiftUI

/// The first page of a paper, with a sticky tab on its edge for every mark.
struct PaperCover: View {
    var paper: Paper
    @Environment(Library.self) private var library
    @State private var image: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            page
            VStack(alignment: .leading, spacing: 4) {
                Text(paper.title)
                    .font(.headline)
                    .fontDesign(.serif)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                if !detail.isEmpty {
                    Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.75))
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(paper.title)
        .accessibilityValue([detail, "\(paper.marks.count) marks"].filter { !$0.isEmpty }.joined(separator: ", "))
        .task(id: paper.hasFile) {
            guard paper.hasFile, image == nil else { return }
            image = await Self.cover(of: library.file(for: paper.id))
        }
    }

    private var page: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(paper.hasFile ? Color.white : Color.white.opacity(0.14))
            .aspectRatio(0.772, contentMode: .fit)
            .overlay {
                if paper.hasFile {
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                } else {
                    Text("Paper deleted,\nreview kept")
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                }
            }
            .clipShape(.rect(cornerRadius: 3))
            .overlay { tabs }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
    }

    /// Tabs sit as far down the edge as the mark is into the paper.
    private var tabs: some View {
        GeometryReader { proxy in
            ForEach(paper.marks) { mark in
                let downThePage = 1 - min(max(mark.start.midY / 800, 0), 1)
                let y = min(max((CGFloat(mark.place.page) + downThePage) / CGFloat(max(paper.pageCount, 1)), 0.03), 0.96)
                UnevenRoundedRectangle(cornerRadii: .init(bottomTrailing: 2, topTrailing: 2))
                    .fill(Color(uiColor: mark.kind.ink).mix(with: .white, by: 0.18))
                    .frame(width: 12, height: 6)
                    .position(x: proxy.size.width + 5, y: proxy.size.height * y)
            }
        }
        .accessibilityHidden(true)
    }

    private var detail: String {
        if paper.sent != nil { return paper.venue }
        return [paper.venue, paper.due.map(Self.dueText) ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    static func dueText(_ date: Date) -> String {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: .now), to: calendar.startOfDay(for: date)).day ?? 0
        return switch days {
        case ..<(-1): "\(-days) days overdue"
        case -1: "Due yesterday"
        case 0: "Due today"
        case 1: "Due tomorrow"
        case 2...14: "Due in \(days) days"
        default: "Due \(date.formatted(.dateTime.day().month(.wide)))"
        }
    }

    nonisolated private static func cover(of url: URL) async -> UIImage? {
        await Task.detached {
            PDFDocument(url: url)?.page(at: 0)?.thumbnail(of: CGSize(width: 520, height: 680), for: .cropBox)
        }.value
    }
}
