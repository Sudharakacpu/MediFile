# MediFile

<img src="MediFile/Assets.xcassets/AppIcon.appiconset/MediFile.png" alt="MediFile app icon" width="112">

**Intelligent Medical Record Organizer for iPhone and iPad**  
BSc (Hons) Computing · iOS Application Development

MediFile helps individuals and families keep prescriptions, lab reports, consultation notes and medical certificates together. Scan a document, review the text recognized on your device, then find it later by date, category, tag or keyword.

> **Coursework prototype.** Use fictional records and sample images for development and demonstrations. MediFile organizes documents and does not diagnose conditions, interpret results or recommend treatment.

## Run the demo

You need a Mac with Xcode and an iOS 26 SDK or later. The MediFile app and widget target iOS 26.0. Allow internet access for the initial Swift Package Manager download.

1. Open [new.xcodeproj](new.xcodeproj) in Xcode and wait for package resolution.
2. Select the **MediFile** scheme and an iPhone or iPad simulator running iOS 26 or later.
3. Press **⌘R**, complete the introduction and choose **Explore the demo** on the account screen. The demo works without a Firebase account or configuration file.
4. Open **Medical Records → Records overview**. Select a category, open a record and choose **Pin to top**. Return to the timeline and enable **Pinned only**.
5. Try **Export PDF** to preview a report, or open **Appointments** and select a visit to schedule a follow-up.

The project still contains legacy target entries named `new`, `newTests` and `newUITests`. Use the **MediFile** scheme for this app. The legacy test targets do not establish test coverage for MediFile.

### Run on a device

Select your development team under **Signing & Capabilities** for both the app and widget. Use a passcode-enabled device to test unlocking and a physical camera to test document scanning. In the simulator, import a sample image or PDF instead.

| Component | Identifier |
| --- | --- |
| App | `com.sudharakaa.MediFile` |
| Widget extension | `com.sudharakaa.MediFile.MediFileWidgets` |
| Shared App Group | `group.com.sudharakaa.MediFile` |

If your team needs different identifiers, update both targets, their entitlements and the shared group identifier in the app and widget code. Register the matching app bundle ID in Firebase.

## Features

| Area | What you can do |
| --- | --- |
| Home | Switch family profiles, review recent records and see the next appointment. |
| Scan | Capture paper documents with VisionKit or import images and PDFs. Review OCR confidence, correct text and confirm suggested metadata. |
| Medical Records | Search verified text, browse tags, pin important documents and filter by date. Explore category counts with Swift Charts. |
| Reports | Select records, optionally include notes and original attachments, preview the PDF and choose where to share it. Combined attachments are limited to 32 MiB. |
| Appointments | Search by doctor or hospital, browse a calendar, set local reminders and schedule follow-ups. |
| Profile | Edit a display name and photo, manage separate family histories, lock the app and request cloud sync. |
| Widgets | Check appointment and follow-up summaries and open the relevant app screen. |

The iPhone interface uses tabs and navigation stacks. Wider iPad layouts use a sidebar and detail panes. The app supports light and dark appearances, Dynamic Type and VoiceOver labels.

## Firebase setup

For registration, sign-in and cross-device record sync, use a dedicated development project.

1. Register the iOS app using the bundle ID from the **MediFile** target.
2. Enable **Authentication → Sign-in method → Email/Password**. Create the default Cloud Firestore database and Cloud Storage bucket.
3. Download the updated `GoogleService-Info.plist` and place it in `MediFile/` with only the app target selected. Git ignores this file. Keep service account keys out of the app and repository.
4. Review [Firestore rules](Firebase/firestore.rules) and [Storage rules](Firebase/storage.rules). Follow the [Firebase setup and verification guide](Firebase/README.md) before deploying. Deployment replaces the selected project's existing rules.
5. Register a test account, save a fictional record in the primary profile and choose **Profile → Sync now**.

### Where data goes

- **On device** — Core Data stores records and appointments. Vision OCR and document classification run locally. Demo data, additional family profiles, profile photos, pins and appointments stay local.
- **On request** — Sync sends primary-profile record metadata, verified text, notes and original attachments to Firebase. Offline changes wait for the next sync. Sync again after deleting a record to propagate the deletion.
- **When sharing** — Review the PDF and its attachments before opening the share sheet. Original files may contain personal details or embedded metadata.

Signing out leaves offline records on the device. Anyone with access to demo mode can see saved demo data. Firebase sync does not provide end-to-end encryption. Authorized project administrators can access cloud data.

## Architecture

MediFile uses SwiftUI, Observation and MVVM. Views present state from view models. Repository protocols separate storage from presentation, and services handle scanning, classification, authentication, reminders and sync.

| Path | Responsibility |
| --- | --- |
| [MediFile/MediFileApp.swift](MediFile/MediFileApp.swift) | App entry point and Firebase startup |
| [Components](MediFile/Components) and [Views](MediFile/Views) | Shared styling, adaptive screens and user actions |
| [ViewModels](MediFile/ViewModels) | Session, dashboard and sync state |
| [Models](MediFile/Models) | Profile, record and appointment types |
| [Repositories](MediFile/Repositories) and [Persistence](MediFile/Persistence) | Data access, demo records, Core Data schema and migrations |
| [Services](MediFile/Services) | Device security, OCR, classification, PDF export and Firebase integration |
| [MediFileWidgets](MediFileWidgets) | WidgetKit extension |
| [Training](Training) | Reproducible Create ML training script |

## On-device classification

The bundled [Core ML model](MediFile/DocumentType.mlmodel) suggests document categories from English text. [DocumentClassifier.swift](MediFile/Services/DocumentClassifier.swift) also uses keyword rules for tags and provider lines. Review suggestions before saving. The model uses synthetic training examples and has no clinical validation.

To regenerate the model on macOS, run the following from the repository root. This writes to `MediFile/DocumentType.mlmodel`. Rebuild the app afterward.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift Training/Train.swift
```

## Manual verification checklist

- [ ] Import a fictional document, correct the OCR text and find the saved record by searching for the correction.
- [ ] Switch profiles and confirm that records and appointments remain separate.
- [ ] Reopen the app offline and check a saved record and its attachment.
- [ ] Preview a multi-record report with and without attachments. Cancel sharing and confirm the originals remain available.
- [ ] Schedule a reminder on a device and check that the widget hides sensitive details.
- [ ] Verify account isolation, offline changes and sync conflicts using the [Firebase guide](Firebase/README.md).
