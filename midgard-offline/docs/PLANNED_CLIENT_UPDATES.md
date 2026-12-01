# Requested PC/Android update flow

Requested 01/12/2026, after Emp/World Boss gameplay approval. **Planned, not
implemented or released by the Wave 43 gameplay checkpoint.**

Desired flow: open the installed game, see the approved version, choose Update,
download and verify the package, then restart. Players should not have to find
and manually replace each release. Update downloads still require Internet;
declining an update or being offline must leave the installed offline game
playable. LAN must not depend on the update service.

PC can use a small launcher that stages a verified update, waits for the game
to close, replaces only application files, then restarts. Keep the save
directory separate and retain the previous known-good application for rollback.
Only approved release manifests may be offered; development checkpoints must
not accidentally become public updates.

Android can download the update within the application and hand it to the
system installer. User confirmation may still be required. Do not promise
silent installation on ordinary unmanaged devices. Preserve the package ID,
signing identity/compatible signing lineage and monotonically increasing
versionCode; never borrow PKMSVV's signing key. Verify the current installed
identity before choosing the first permanent release identity.

Both platforms need an authenticated release manifest/package verification,
interrupted-download recovery, staging/rollback, sufficient-space checks and
a real old-save/new-client upgrade test. No original service/login/updater
should be re-enabled as a shortcut. No public deployment is authorized until
the owner approves the gameplay preview.

References: [Android PackageInstaller](https://developer.android.com/reference/android/content/pm/PackageInstaller.SessionParams),
[Android app signing](https://developer.android.com/studio/publish/app-signing).
