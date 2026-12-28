<img src="Artwork/icon-light.png" width="96" alt="">

# Refereader

Peer review on iPad and iPhone. Mark the PDF with Apple Pencil or a finger, and every comment lands in the right box of the review form with its section and line number.

Free for everyone, open source, and it collects nothing.

<p>
<img src="Artwork/ipad-review.png" height="520" alt="A paper on iPad with marked passages. Beside it, the review sorted into the boxes of the form.">
<img src="Artwork/iphone-comment.png" height="520" alt="A marked passage on iPhone with its comment. The section and line numbers are filled in.">
</p>

## What it does

- **Five pens** for major points, minor points, typos, questions and strengths. Underline, circle, swipe, or draw down the margin for whole lines.
- **Finds the place for you.** "Section 3.2, line 93" or "Table 1, page 2" is filled in from the page, including the printed line numbers of ACM, IEEE and Springer review copies.
- **Fits the form.** Layouts for HotCRP, EasyChair and journals, or boxes you set up yourself. Copy each box into the review site.
- **Keeps committee notes apart** from what the authors will read.
- **Reads your tone.** A word list points out phrases that sound like Reviewer 2.
- **Shares the review** as a marked PDF with ordinary annotations and a list of comments, or as plain text. Committee notes stay out unless you add them.
- **Deletes the paper when you are done,** as many venues ask, and keeps your review.

It does not write reviews. There is no AI in it, because many venues forbid giving submissions to AI tools.

## Privacy

There is no account, no analytics and no networking code. Papers and reviews stay on the device until you share them. The [privacy policy](PRIVACY.md) has the details.

## Build it

You need Xcode 26 or later and nothing else.

1. Open `Refereader.xcodeproj`.
2. Choose an iPad or iPhone simulator with iOS 26 or later and press Run.
3. Tap "Try it on a sample paper".

To run it on your own device, create `Local.xcconfig` as described in `Config.xcconfig`. Run the tests with Command-U.

## How it works

Everything that reads the page is in `Engine` and works from word positions alone.

| File | What it does |
| --- | --- |
| `PageLayout` | Finds lines, columns and printed line numbers |
| `StrokeReading` | Turns a pen stroke into words, lines or an area |
| `PaperMap` | Finds headings, captions and equations, and says where a mark is |
| `ReviewWriter`, `ReviewForm` | Turn marks into the text for each box |
| `MarkedPDF` | Writes the copy with annotations and a list of comments |
| `ToneCheck` | The word list |
| `Library` | Keeps each paper in its own folder on the device |

`App` is the interface, in SwiftUI with PDFKit for the pages. `Papers` holds the LaTeX sources of the sample paper and of the filler papers used in the tests. Debug builds started with `-demo` open the sample paper with a finished review, for screenshots. [APPSTORE.md](APPSTORE.md) has the store text and the release steps.

The sample paper is invented, and so are its system, measurements and mistakes. The papers in its reference list are real.

## Known limits

- Scanned PDFs can be marked, but without section and line numbers.
- Unusual templates can confuse the section and line numbers. Please [report](CONTRIBUTING.md) those.

## Similar projects

[pdfannots](https://github.com/0xabu/pdfannots) turns the annotations of a PDF into a review on the command line. Refereader does the marking and the writing in one place on a tablet or phone.

## License

[MIT](LICENSE). Contributions are welcome, see [CONTRIBUTING](CONTRIBUTING.md).

HotCRP, EasyChair, ACM, IEEE and Springer are names of their owners. This project is not connected to them.
