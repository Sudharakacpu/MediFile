# MediFile Firebase setup

Use a dedicated development project and fictional documents. The included rules deny access outside MediFile's user paths. Deploying them replaces the selected project's existing rules, so review or merge any existing policies first.

1. Register the Apple app with bundle ID `com.sudharakaa.MediFile`. Enable Email/Password sign-in, create the default Firestore database and provision the default Firebase Storage bucket.
2. Download the updated `GoogleService-Info.plist` after provisioning Storage. Add it under `MediFile/` with only the MediFile target selected. The client reads BUNDLE_ID, PROJECT_ID, API_KEY and STORAGE_BUCKET. The file is ignored by Git. Never bundle a service account key.
3. With Firebase CLI installed and authenticated, run these commands from this directory, substituting the development project ID.

```sh
firebase login
firebase deploy --only firestore:rules,storage --project YOUR_DEVELOPMENT_PROJECT_ID
```

4. Use a device with a passcode. Register a test account, unlock it, save a fictional PDF and confirm **Profile → Sync now**. Check Firestore under `users/{uid}/records/{recordID}` and Storage under `users/{uid}/attachments/{objectID}`.
5. Sign in on another device with the same account and sync to retrieve the record. Edit while offline, reconnect and sync. Delete and sync again. Verify that the blob disappears and the Firestore document holds only a deletion marker. A second account and an anonymous client must be denied access to the first user's documents and blobs. Validate those rules with the Firebase rules simulator before using the project.

## Scope and recovery

Sync is manual and limited to the primary profile's medical records. Appointments and demo records remain local. Original attachments may include embedded metadata. Cloud data is readable by authorized project administrators. This build does not implement end-to-end encryption.

The app compares Core Data with a protected per-profile checkpoint on each sync. Pending changes survive restarts. Firestore writes use version preconditions. New blobs have unique names so interrupted replacements can be retried. Deleting a record locally requires another sync to remove its cloud copy. Server retention and bucket soft-delete settings can preserve older files.

Concurrent edits are left intact. Reconcile both devices to the same record details and attachment, then sync again. For an edit versus deletion conflict, preserve any needed copy before deciding whether to delete the edited record. Never remove the checkpoint to resolve a conflict.
