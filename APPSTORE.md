# Publishing Refereader on the App Store

## 1. Once per app

1. **Account in the project.** Create `Local.xcconfig` as described in `Config.xcconfig`, with the team ID and the bundle ID. The bundle ID can never change after the first release.
2. **App record.** In [App Store Connect](https://appstoreconnect.apple.com/apps) choose **+ New App**: platform *iOS*, name *Refereader: Paper Review*, language *English (U.S.)*, the bundle ID from step 1, SKU `refereader`. If the bundle ID is not in the list, register it first under Certificates, Identifiers & Profiles, without any capabilities.

## 2. Build and upload

1. Raise `CURRENT_PROJECT_VERSION` if this version was uploaded before.
2. In Xcode choose **Any iOS Device (arm64)** as the destination, then **Product > Archive**.
3. In the Organizer choose **Distribute App > App Store Connect > Upload**.

The build appears under TestFlight after a few minutes and can then be picked on the version page.

## 3. The listing

**Name** (30): `Refereader: Paper Review`

**Subtitle** (30): `Mark PDFs, write peer reviews`

**Promotional text** (170):
> Mark the paper with Apple Pencil or a finger. Every comment gets its section and line number and lands in the right box of the review form. Free and open source.

**Description:**
> Refereader is for everyone who reviews papers for conferences and journals.
>
> Pick a pen and mark the PDF. Refereader fills in where the mark is, such as "Section 3.2, line 93" or "Table 1, page 2", and sorts your comments into the boxes of the review form. When you are done, copy each box into the review site.
>
> MARK
> • Five pens: major points, minor points, typos, questions and strengths
> • Underline, circle or swipe with Apple Pencil or a finger
> • Draw down the margin to mark whole lines
> • Reads the line numbers printed on review copies
>
> WRITE
> • Layouts for HotCRP, EasyChair and journals, or your own boxes
> • Notes for the committee stay apart from what the authors will read
> • Points out comments that are missing and phrases that sound harsh
>
> SHARE
> • A marked PDF with a list of comments that opens in any PDF app
> • Or the whole review as text
>
> PRIVATE
> • Papers and reviews stay on your device
> • No account, no ads, no tracking, no AI
> • Delete the paper when you are done and keep your review
>
> Refereader does not write reviews for you. The judgment is yours, and it takes care of the rest.
>
> Free for everyone, with no purchases. The source code is public.
>
> HotCRP and EasyChair are names of their owners. Refereader is not connected to them.

**Keywords** (100): `referee,reviewer,manuscript,journal,conference,academic,research,annotate,highlight,science,thesis`

**Support URL:** `https://github.com/Open-App-Studio/refereader/issues`
**Marketing URL:** `https://github.com/Open-App-Studio/refereader`
**Privacy Policy URL:** `https://github.com/Open-App-Studio/refereader/blob/main/PRIVACY.md`

**Category:** Productivity, second Education. **Price:** Free. **Age rating:** answer "None" and "No" everywhere. **Copyright:** `2026 Open App Studio`

**App Privacy:** Data Not Collected.

**Export compliance** is answered in the build: `ITSAppUsesNonExemptEncryption` is `false`.

**Screenshots** are in `AppStore/screenshots`: six for iPhone 6.3", the same six for iPhone 6.9", and six for iPad 13". Upload them in the order of their numbers, because the pen in the first one runs into the second.

**Notes for App Review** answer what Apple asks about every new app (guideline 2.1):

> PURPOSE AND AUDIENCE
> Refereader is for researchers who review papers for conferences and journals. Reviewers read a PDF, collect comments and then sort them by hand into the boxes of a review form, looking up section and line numbers again. In Refereader they mark the PDF, and each comment gets its section and line number and lands in the right box.
>
> HOW TO TRY IT
> No account or sign-in is needed, and a sample file is included.
> 1. Tap "Try it on a sample paper" on the first screen.
> 2. Tap a pen, then tap a word or swipe along a few words to mark them, and type a comment.
> 3. Tap the review button in the toolbar to see the comments sorted into the form. "Copy" copies a box.
> 4. Tap Share to make a marked PDF or plain text.
> The sample paper was written for this app and its content is invented.
>
> EXTERNAL SERVICES
> None. The app contains no networking code, no third-party SDKs and no AI, and collects no data.
>
> REGIONS
> The app is the same in all regions. It is in English.
>
> REGULATED INDUSTRY OR PROTECTED MATERIAL
> Neither. HotCRP and EasyChair are named only to say which review forms the layouts fit.
>
> PURCHASES
> None. The app is free, without In-App Purchase. The source code is public at https://github.com/Open-App-Studio/refereader

Apple also asks for a **screen recording from a real device** that starts with opening the app and shows the usual steps. Record it on an iPhone or iPad with the build you submit, and attach it to the App Review Information.

## 4. New screenshots

Set the launch argument `-demo` and the environment variable `SCREENSHOTS` to a folder on the Mac, then run the app in the Simulator on an iPhone and an iPad. It walks through its screens and saves the pictures, together with the marked PDF and the five pens. The store pictures were put together from these.
