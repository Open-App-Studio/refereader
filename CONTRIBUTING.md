# Contributing

Bug reports, ideas and pull requests are welcome.

## Reporting a problem

Most problems come from the layout of one PDF. Please say which template it uses (ACM, IEEE, Springer and so on), what you marked and what the app caught instead.

**Never attach a paper you are reviewing.** Submissions are confidential and issues are public. A public paper in the same template, or a few pages of filler text, shows the problem just as well.

## Changing the code

1. Open `Refereader.xcodeproj` in Xcode 26 or later. There is nothing else to install.
2. Run the tests with Command-U on an iPad simulator.
3. If you change how pages are read, add a test. The PDFs in `Tests/Fixtures` are built from the sources in `Papers`.

## What the app stays

- Free, without ads, purchases or accounts.
- Offline. A change that adds networking, analytics or a service will not be merged.
- Without generated reviews. Many venues forbid giving submissions to AI tools, and the review is the reviewer's own work.
- Without outside packages, unless there is no reasonable other way.

By contributing you agree that your work is released under the [MIT License](LICENSE).
