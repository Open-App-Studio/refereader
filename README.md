<p align="center">
  <img src="Artwork/icon-light.png" width="96" alt="Refereader app icon">
</p>

<h1 align="center">Refereader: peer review of paper PDFs on iPad and iPhone</h1>

<p align="center">
  Read the submission and mark what matters with Apple Pencil or a finger.<br>
  Every comment lands in the right box of the review form, with its section and line number.
</p>

<p align="center">
  <a href="https://github.com/Open-App-Studio/refereader/actions/workflows/build.yml"><img src="https://github.com/Open-App-Studio/refereader/actions/workflows/build.yml/badge.svg" alt="Build status"></a>
  <img src="https://img.shields.io/badge/iOS%20%C2%B7%20iPadOS-26%2B-2F4A3C?logo=apple" alt="iOS and iPadOS 26 or later">
  <img src="https://img.shields.io/badge/SwiftUI-PDFKit-2F6246?logo=swift&amp;logoColor=white" alt="Written in SwiftUI with PDFKit">
  <img src="https://img.shields.io/badge/dependencies-none-5B7F95" alt="No dependencies">
  <img src="https://img.shields.io/badge/tracking-none-6B3FA0" alt="No tracking">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Open-App-Studio/refereader?color=B3202C" alt="MIT license"></a>
  <a href="https://github.com/Open-App-Studio/refereader/stargazers"><img src="https://img.shields.io/github/stars/Open-App-Studio/refereader?style=social" alt="GitHub stars"></a>
</p>

<p align="center">
  No account · No ads · No AI · No tracking · Free and open source
</p>

<p align="center">
  <b>Coming soon to the App Store.</b> Until then, you can <a href="#build-and-run">build it from source</a> in a few minutes.
</p>

<p align="center">
  <img src="Artwork/iphone-comment.png" width="200" alt="A marked claim in the abstract with its comment. The section and line numbers are filled in.">
  <img src="Artwork/iphone-question.png" width="200" alt="A question about a number in the evaluation, marked in purple">
  <img src="Artwork/iphone-review.png" width="200" alt="The finished review, sorted into the boxes of the form, each with a Copy button">
  <img src="Artwork/iphone-share.png" width="200" alt="The share screen: send the marked PDF or plain text">
</p>

Refereader is a free, open-source **peer review app** for researchers who read submissions on an iPad or iPhone. It is a **PDF annotator** and a **review form** in one. You mark the paper, and the app keeps track of where each comment belongs, so there is nothing to look up again when the review is due.

It does not write reviews. There is no AI in it, because many venues forbid giving submissions to AI tools.

If Refereader is useful to you, a ⭐ on GitHub helps other reviewers find it.

## Contents

- [Features](#features)
- [On iPad and iPhone](#on-ipad-and-iphone)
- [Privacy](#privacy)
- [Build and run](#build-and-run)
- [How it works](#how-it-works)
- [Known limits](#known-limits)
- [Contributing](#contributing)

## Features

- **Five pens.** Major points, minor points, typos, questions and strengths. Underline, circle or swipe over a passage, or draw down the margin to take whole lines.
- **The place is filled in.** "Section 3.2, line 93" or "Table 1, page 2" comes from the page itself, including the printed line numbers of ACM, IEEE and Springer review copies.
- **Fits the form.** Layouts for HotCRP, EasyChair and journals, or boxes you set up yourself. Every box has its own **Copy** button for the review site.
- **Committee notes stay apart.** Confidential remarks have their own box and are left out of everything you share, unless you add them.
- **Reads your tone.** A word list on the device points out phrases that sound like Reviewer 2.
- **Marked PDF.** Share a copy of the paper with ordinary PDF annotations and a list of all comments at the end. Plain text works too.
- **Deletes the paper when you are done.** Many venues ask for that. Your review stays.
- **Due dates.** Each paper shows its venue and how long you have left.

## On iPad and iPhone

The review sits next to the paper on iPad and slides up over it on iPhone. Everything works on both. So far the app has been run in the Simulator, on iPhone 18 Pro and iPad Pro 13-inch.

<p align="center">
  <img src="Artwork/ipad-review.png" width="640" alt="Refereader on iPad: the marked paper on the left, the review sorted into the boxes of the form on the right">
</p>

With a keyboard attached, these shortcuts work:

| Shortcut | Action |
| --- | --- |
| ⌘N | Add a paper |
| ⌘1 to ⌘5 | Pick a pen |
| ⌘Return | Finish the comment |
| ⌘Z | Undo |
| ⌘R | Show or hide the review |
| ⌘E | Share the review |

## Privacy

Submissions are confidential, so Refereader contains no networking code at all.

- No account, server, analytics, tracking or ads.
- No third-party SDKs or package dependencies.
- Papers and reviews are stored on your device, inside the app.
- The PDF of a paper is kept out of device backups.
- Something leaves the app only when you copy or share it.

See [PRIVACY.md](PRIVACY.md).

## Requirements

- iOS 26 or iPadOS 26 or later
- Xcode 26 or later to build

## Build and run

1. Clone the repository and open `Refereader.xcodeproj`.
2. Pick an iPad or iPhone simulator and press **Run**.
3. Tap **Try it on a sample paper**.

To run it on your own device, create a file named `Local.xcconfig` next to `Config.xcconfig`:

```
DEVELOPMENT_TEAM = your Apple Developer team ID
APP_BUNDLE_ID = a bundle ID of your own
```

Git ignores that file, so your account stays out of the repository. A free Apple ID is enough.

From the command line:

```bash
xcodebuild -project Refereader.xcodeproj -scheme Refereader \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Run the tests with **⌘U**.

### Debug options

Debug builds accept two options, which are handy for screenshots. Set them under *Scheme → Run → Arguments*.

| Option | Effect |
| --- | --- |
| `-demo` (argument) | Opens a sample paper with a finished review. Your own papers are left alone. |
| `SCREENSHOTS` (environment variable) | Together with `-demo`, walks through the screens in the Simulator and saves pictures to this folder on the Mac. |

## How it works

A PDF has no sections or line numbers, only words at positions. The `Engine` folder works the rest out from those positions, without any model or service.

| File | What it does |
| --- | --- |
| `PageLayout` | Finds lines, columns and printed line numbers |
| `StrokeReading` | Turns a pen stroke into words, lines or an area |
| `PaperMap` | Finds headings, captions and equations, and says where a mark is |
| `ReviewWriter`, `ReviewForm` | Turn the marks into the text for each box |
| `MarkedPDF` | Writes the copy with annotations and the list of comments |
| `ToneCheck` | Holds the word list for the tone hints |
| `Library` | Keeps each paper in its own folder on the device |

## Project layout

```
App/        Interface in SwiftUI, with PDFKit for the pages
Engine/     Page reading, review text, marked PDF and storage
Tests/      Engine tests, run on the sample paper (ACM) and on IEEE, Springer and plain pages
Papers/     LaTeX sources of the sample paper and the test papers
Artwork/    App icon and the pictures on this page
AppStore/   App Store screenshots
```

The sample paper is invented, and so are its system, measurements and mistakes. The papers in its reference list are real. [APPSTORE.md](APPSTORE.md) has the store text and the release steps.

## Known limits

- Scanned PDFs can be marked, but without section and line numbers.
- Unusual templates can confuse the section and line numbers. Please [report](CONTRIBUTING.md) those.
- The app is in English only.

## Contributing

Bug reports, ideas and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). Please never attach a paper you are reviewing, because issues are public.

For work on the command line, [pdfannots](https://github.com/0xabu/pdfannots) turns the annotations of a PDF into review text.

## License

[MIT](LICENSE)

HotCRP, EasyChair, ACM, IEEE and Springer are names of their owners. This project is not connected to them.
