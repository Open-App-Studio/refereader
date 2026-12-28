import Foundation
import Observation
import PDFKit

/// The papers on the desk. Each one is a folder with the PDF and the review, on this device only.
@MainActor
@Observable
final class Library {
    enum Problem: LocalizedError {
        case unreadable, locked, noText

        var errorDescription: String? {
            switch self {
            case .unreadable: "This file can’t be opened"
            case .locked: "This PDF is locked"
            case .noText: "This PDF is a scan"
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .unreadable: "Choose a PDF file and try again."
            case .locked: "Save a copy without a password, then add that copy."
            case .noText: "You can still mark it, but notes will only say which page they are on."
            }
        }
    }

    private(set) var papers: [Paper] = []
    var problem: Problem?
    private(set) var isAdding = false

    private let folder: URL
    @ObservationIgnored private var readings: [Paper.ID: PaperReading] = [:]

    init(folder: URL = .applicationSupportDirectory.appending(path: "Papers", directoryHint: .isDirectory)) {
        self.folder = folder
        load()
    }

    var open: [Paper] {
        papers.filter { $0.sent == nil }.sorted {
            ($0.due ?? .distantFuture, $1.added) < ($1.due ?? .distantFuture, $0.added)
        }
    }

    var sent: [Paper] {
        papers.filter { $0.sent != nil }.sorted { $0.sent! > $1.sent! }
    }

    func paper(_ id: Paper.ID) -> Paper? { papers.first { $0.id == id } }

    func file(for id: Paper.ID) -> URL { folder(for: id).appending(path: "paper.pdf") }

    func reading(for id: Paper.ID) async -> PaperReading? {
        if let reading = readings[id] { return reading }
        let reading = await PaperReading.read(file(for: id))
        readings[id] = reading
        return reading
    }

    // MARK: Changes

    /// Copies a PDF in and reads it. Returns the new paper.
    @discardableResult
    func add(_ url: URL, venue: String = "") async -> Paper.ID? {
        isAdding = true
        defer { isAdding = false }
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }

        let id = UUID()
        do {
            try FileManager.default.createDirectory(at: folder(for: id), withIntermediateDirectories: true)
            try copy(url, to: file(for: id))
        } catch {
            try? FileManager.default.removeItem(at: folder(for: id))
            problem = .unreadable
            return nil
        }
        let document = PDFDocument(url: file(for: id))
        guard let document, !document.isLocked, document.pageCount > 0,
              let reading = await PaperReading.read(file(for: id)) else {
            try? FileManager.default.removeItem(at: folder(for: id))
            problem = document?.isLocked == true ? .locked : .unreadable
            return nil
        }
        protect(file(for: id))
        readings[id] = reading
        if !reading.hasText { problem = .noText }

        let name = url.deletingPathExtension().lastPathComponent
        papers.append(Paper(
            id: id,
            title: reading.title ?? name,
            venue: venue,
            pageCount: document.pageCount,
            numbering: reading.map.numbering
        ))
        save(id)
        return id
    }

    func change(_ id: Paper.ID, _ edit: (inout Paper) -> Void) {
        guard let index = papers.firstIndex(where: { $0.id == id }) else { return }
        var paper = papers[index]
        edit(&paper)
        guard paper != papers[index] else { return }
        papers[index] = paper
        save(id)
    }

    /// Deletes the paper together with its review.
    func remove(_ id: Paper.ID) {
        papers.removeAll { $0.id == id }
        readings[id] = nil
        try? FileManager.default.removeItem(at: folder(for: id))
    }

    /// Deletes only the PDF, as many venues ask reviewers to do, and keeps the review.
    func removeFile(of id: Paper.ID) {
        try? FileManager.default.removeItem(at: file(for: id))
        readings[id] = nil
        change(id) { $0.hasFile = false }
    }

    /// Writes a marked copy of the paper for sharing. Older copies are cleared first.
    func exportMarked(_ id: Paper.ID, options: MarkedPDF.Options) async -> URL? {
        guard let paper = paper(id), paper.hasFile else { return nil }
        let exports = URL.temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: exports)
        let copy = MarkedPDF(paper: paper, reading: await reading(for: id), options: options)
        let folder = exports.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        return try? await copy.write(from: file(for: id), to: folder)
    }

    // MARK: Disk

    /// Coordinated, so a file that is still in iCloud is downloaded first.
    private func copy(_ source: URL, to destination: URL) throws {
        var coordination: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordination) { url in
            do { try FileManager.default.copyItem(at: url, to: destination) } catch { failure = error }
        }
        if let error = coordination ?? failure { throw error }
    }

    private func folder(for id: Paper.ID) -> URL {
        folder.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    private func review(for id: Paper.ID) -> URL { folder(for: id).appending(path: "review.json") }

    private func save(_ id: Paper.ID) {
        guard let paper = paper(id), let data = try? JSONEncoder().encode(paper) else { return }
        try? data.write(to: review(for: id), options: [.atomic, .completeFileProtectionUnlessOpen])
    }

    private func load() {
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        papers = folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "review.json")) else { return nil }
            return try? JSONDecoder().decode(Paper.self, from: data)
        }
    }

    /// Submissions are confidential: keep the PDF out of backups and encrypted while the device is locked.
    private func protect(_ url: URL) {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: url.path(percentEncoded: false)
        )
    }
}
