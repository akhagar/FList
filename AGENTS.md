# AGENTS.md

## Project

OurStock is a native SwiftUI household inventory app for iPhone, iPad, and Apple Watch. Open `FList.xcodeproj` with an Xcode installation that includes iOS and watchOS SDKs. The deployment targets are iOS 26.0 and watchOS 26.0.

- `FList/` contains the iPhone and iPad app. `FListApp.swift` is the entry point, `Views/` contains the SwiftUI screens, and `Intents/` contains the Siri and Shortcuts integration.
- `FList/Models/` contains item, household, and recipe models and model logic. `FList/Store/FListStore.swift` coordinates app state, `LocalPersistence.swift` handles local snapshots, and `CloudKitService.swift` handles iCloud records, sharing, and subscriptions.
- `FListWatch/` is the Watch app. `WatchStore.swift` talks directly to CloudKit and compiles some sources from `FList/`.
- `FListWidgets/` is the WidgetKit extension. `FList/Widgets/` contains snapshot types and storage shared with the extension, plus app-side snapshot building and publishing.

The shared `FList` scheme builds the iOS app and embeds the Watch app and widget extension. Use the `FListWatch` scheme with a Watch destination for Watch-specific work. Xcode target membership is explicit in `project.pbxproj`. When adding, moving, or deleting a source or resource, update the relevant build phases and check every target that uses it.

## Implementation

- Route iOS list mutations through `FListStore`. Reuse `ItemAddition` for the existing merge and restock rules. Check `WatchStore` when changing item behavior or shared model code.
- Keep persisted data compatible with existing local snapshots and CloudKit records. Preserve how older clients distinguish groceries from other records stored under the `ShortageItem` record type. Keep notification events and item status changes in the same CloudKit transaction.
- Keep the CloudKit container in `AppConfig.swift` aligned with the iOS and Watch entitlements. Debug uses Development and Release uses Production. Changes that add CloudKit record types or fields require a Production schema deployment before release.
- Keep widgets on the existing App Group snapshot path. Preserve snapshot loading for existing installs and keep photos, notes, and credentials out of snapshots.
- Use the existing string catalogs for user-facing text and provide English, Hebrew, and Russian values. Use the catalog for the affected surface, including the widget catalog and the App Shortcuts catalog where applicable. Check right-to-left layout when changing UI.

## Verification

For an unsigned simulator compile from the repository root, run:

```sh
xcodebuild -project FList.xcodeproj -scheme FList -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .derivedData CODE_SIGNING_ALLOWED=NO build
```

If the active developer directory points to Command Line Tools, set `DEVELOPER_DIR` for the invocation to your Xcode installation's `Contents/Developer` directory.

`Tests/` contains standalone Swift executables with individual `@main` entry points. Compile and run the relevant check separately with `xcrun swiftc -parse-as-library`. [README.md](README.md) has commands for widgets, shortcuts, notifications, and CloudKit record encoding. The barcode and item-name suggestion checks list their companion sources in their file headers.

For changes involving live CloudKit sharing, push delivery, Siri, or Watch background refresh, use the signed-device scenarios in [README.md](README.md) for end-to-end verification. Report which builds and checks ran and which device behaviors remain unverified.
