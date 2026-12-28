#if DEBUG
import SwiftUI

/// A finished review of the sample paper, for screenshots.
///
/// Launch a debug build with `-demo`. The papers on the device are left alone.
/// In the Simulator, set `SCREENSHOTS` to a folder on the Mac to have the pictures saved there.
@MainActor
enum Demo {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-demo")

    static func library() -> Library {
        let folder = URL.temporaryDirectory.appending(path: "Demo", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        return Library(folder: folder)
    }

    private static let marks: [(kind: Mark.Kind, page: Int, text: String, comment: String)] = [
        (.major, 0, "first system to make on-chain verification practical",
         "zkBridge already verifies consensus proofs on chain. Please say what is new compared with it and soften this claim."),
        (.major, 1, "Each measurement was taken once.",
         "One run says nothing about variance. Please repeat each measurement and report the spread."),
        (.major, 0, "It is obvious that our construction is not affected by this attack",
         "This needs an argument. A client that was offline for long can be given a valid proof of the wrong fork."),
        (.minor, 1, "We did not compare against other light clients",
         "Numbers for one existing light client would show what the design gains."),
        (.question, 0, "Groth16 needs a trusted setup for every circuit.",
         "Who runs the setup, and how does it fit the claim that the system is fully trustless?"),
        (.question, 1, "Proving takes 3.1 seconds for 512 validators",
         "Table 1 adds up to 4.1 seconds. Which number is right?"),
        (.typo, 0, "then", "than"),
        (.typo, 0, "recieves", "receives"),
        (.typo, 0, "payed", "paid"),
        (.strength, 0, "The verifier only ever sees one proof",
         "A clear idea. The cost on chain stays the same however long the client was offline."),
    ]

    /// Puts the reviewed sample paper into an empty library.
    static func fill(_ library: Library) async -> Paper.ID? {
        guard library.papers.isEmpty,
              let url = Bundle.main.url(forResource: "Sample", withExtension: "pdf"),
              let id = await library.add(url, venue: "Sample conference"),
              let reading = await library.reading(for: id) else { return nil }
        library.change(id) { paper in
            paper.due = Calendar.current.date(byAdding: .day, value: 6, to: .now)
            paper.summary = "The paper presents a light client that folds many validator set changes into one proof, "
                + "so a contract can catch up with a remote chain after any number of epochs."
            for item in marks {
                let layout = reading.pages[item.page]
                guard let caught = find(item.text, in: layout) else {
                    assertionFailure("“\(item.text)” is not on page \(item.page + 1)")
                    continue
                }
                paper.insert(Mark(
                    kind: item.kind, shape: caught.shape, boxes: caught.boxes, quote: caught.quote,
                    place: reading.map.place(of: caught, on: item.page, layout: layout), comment: item.comment
                ))
            }
        }
        await saveMaterial(from: library, id: id)
        return id
    }

    private static let folder = ProcessInfo.processInfo.environment["SCREENSHOTS"].map {
        URL(filePath: $0, directoryHint: .isDirectory)
    }

    /// The marked PDF and the pens on their own, for pictures that are put together outside the app.
    private static func saveMaterial(from library: Library, id: Paper.ID) async {
        guard let folder else { return }
        if let file = await library.exportMarked(id, options: .init()), let data = try? Data(contentsOf: file) {
            try? data.write(to: folder.appending(path: "marked.pdf"))
        }
        for kind in Mark.Kind.allCases {
            let renderer = ImageRenderer(content: PenDrawing(kind: kind).frame(width: 34, height: 110))
            renderer.scale = 16
            try? renderer.uiImage?.pngData()?.write(to: folder.appending(path: "pen-\(kind.rawValue).png"))
        }
    }

    /// Walks through the screens and takes a picture of each.
    static func tour(_ model: ReaderModel, showsReview: Binding<Bool>, exports: Binding<Bool>) async {
        guard isOn, let folder, let window else { return }
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad {
            window.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
        }
        func shoot(_ name: String) async {
            try? await Task.sleep(for: .seconds(2.5))
            let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
            let file = folder.appending(path: "\(isPad ? "ipad" : "iphone")-\(name).png")
            do { try picture.pngData()?.write(to: file) } catch { print("No screenshot:", error) }
        }

        await shoot("1-page")
        for (name, mark) in [("2-comment", model.paper?.marks(.major).first), ("3-question", model.paper?.marks(.question).last), ("6-argument", model.paper?.marks(.major)[1])] {
            guard let mark else { continue }
            model.show(mark.id)
            await shoot(name)
        }
        if let first = model.paper?.marks(.major).first { model.show(first.id) }
        try? await Task.sleep(for: .seconds(1))
        model.open(nil)
        showsReview.wrappedValue = true
        if !isPad {
            // The boxes of the form are further down the sheet.
            try? await Task.sleep(for: .seconds(1))
            let sheet = window.rootViewController?.presentedViewController
            sheet?.sheetPresentationController?.selectedDetentIdentifier = .large
            try? await Task.sleep(for: .seconds(1))
            scrollView(in: sheet?.view)?.setContentOffset(CGPoint(x: 0, y: 330), animated: false)
        }
        await shoot("4-review")
        showsReview.wrappedValue = false
        try? await Task.sleep(for: .seconds(1))
        exports.wrappedValue = true
        await shoot("5-export")
        exports.wrappedValue = false
        print("Screenshots are in", folder.path())
    }

    private static func scrollView(in view: UIView?) -> UIScrollView? {
        guard let view else { return nil }
        if let found = view as? UIScrollView, found.contentSize.height > found.bounds.height { return found }
        return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    /// The first place where the words of a sentence follow each other, across line ends too.
    private static func find(_ text: String, in layout: PageLayout) -> Caught? {
        let words = layout.lines.flatMap(\.words)
        let letters = { (word: Word) in word.text.filter { $0.isLetter || $0.isNumber } }
        let wanted = text.filter { $0.isLetter || $0.isNumber }
        for start in words.indices {
            var found = ""
            for end in start..<words.endIndex {
                found += letters(words[end])
                if found == wanted { return layout.words(in: words[start...end].map(\.box)) }
                if !wanted.hasPrefix(found) { break }
            }
        }
        return nil
    }
}
#endif
