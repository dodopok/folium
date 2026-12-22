# Folium

An iPhone app for a home library shared by two people. It shows the real bookcase, shelf by shelf, finds any book, and
adds new ones from a photo of the cover, the spine, the barcode or a whole shelf. It also keeps a comic collection
that fills up one cover at a time.

The app speaks Portuguese; the code is in English.

## How it is organised

```
App/
  Core/            Models, search, shelf layout and the library store. No screens, no network.
  DesignSystem/    Colours, type, motion, shared components and the drawn spines and covers.
  Features/        One folder per screen.
  Services/
    Recognition/   Reads photos: on the device first, through the server when there is one.
    Metadata/      Finds books by title, author or ISBN on Google Books, Open Library and BrasilAPI.
    Cloud/         Keeps both iPhones in sync through iCloud.
Tests/             Mirrors App/.
Server/            Small Node service that holds the Claude key. The app never sees it.
Scripts/           Server deploy, Claude key and TestFlight.
```

Every spine is drawn until its shelf is photographed. When the photo is confirmed, the app cuts out each spine, undoes
the perspective and shows it on the bookcase. The drawing stays for books with something in front of them and for
photos read without the server, which is what finds the exact corners. The page of a book can also take a photo of its
spine alone.

The library is a set of plain values in one JSON file plus a folder of photos. `CloudSync` mirrors it to a CloudKit
zone, and the owner shares that zone with an invitation.

## Running the app

Needs Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
```

```bash
xcodegen generate && open Folium.xcodeproj
```

The Xcode project is generated from `project.yml` and is not in the repository.

### What is left out on purpose

These files are personal and ignored by Git. The app builds and runs without them.

| File | What it is |
| --- | --- |
| `App/Resources/seed.json` | The books the library starts with |
| `App/Resources/Covers/` | Their covers, named by ISBN |
| `App/Config/Secrets.xcconfig` | Apple team, server address, app token and Google Books key |

To sign the app, create `App/Config/Secrets.xcconfig`:

```
DEVELOPMENT_TEAM = YOURTEAMID
```

### Searching for new books

Google Books refuses most requests without a key, and it is the source that knows the most Brazilian books. Without the
key, the app still searches Open Library and looks up ISBNs on BrasilAPI. To add it:

1. In the [Google Cloud console](https://console.cloud.google.com/apis/library/books.googleapis.com), enable the Books
   API in any project and create an API key.
2. Restrict the key to the Books API and to the iOS app `com.dodopok.Folium`, because it travels inside the app.
3. Add it to `App/Config/Secrets.xcconfig` and send a new version:

```
FOLIUM_GOOGLE_BOOKS_KEY = YOURKEY
```

## The server

`POST /v1/identify` takes a photo and answers with the book, the spines on a shelf or the comic number. Requests need
the app token, there is a daily limit, and neither photos nor answers are logged. Answers stay in memory for ten
minutes, so a phone that loses the connection can send the same photo again without paying for another reading.

```bash
Scripts/deploy-server.sh
```

```bash
Scripts/set-claude-key.sh
```

The second script asks for the key without showing it and sends it straight to Railway. Versions sent with
`Scripts/testflight.sh` already include the address and the token, so they start using the server right away.

To send a version to TestFlight, with the Apple account that is signed in to Xcode:

```bash
Scripts/testflight.sh
```

### iCloud in production

TestFlight uses the production environment of CloudKit, which only accepts record types that were deployed to it. The
types `Item` and `cloudkit.share` were deployed on 2026-12-21. When `CloudKit/schema.ckdb` changes, in the
[CloudKit Console](https://icloud.developer.apple.com):

1. Import the file in Development. Importing replaces the types there, so share any private zone afterwards to have
   `cloudkit.share` created again.
2. Use "Deploy Schema Changes" to copy the schema to Production. Types and fields cannot be removed after that.

Records that iCloud refused are sent again the next time the app opens.

Without the server, the app still reads barcodes, covers and spines on the device, with less accuracy on hard photos.

## Tests

```bash
xcodebuild test -scheme Folium -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

```bash
cd Server && npm ci && npm test
```

`FOLIUM_TEMPORARY_LIBRARY=1` in the scheme's environment starts a debug build from scratch, in a temporary library and with iCloud off.
