# PC/Android client updates — Wave 43

Implemented in source on 01/12/2026 at the owner's request. The owner has now requested Web publication and GitHub beta packages;
see GITHUB_RELEASE_GUIDE.md for the current workflow and release evidence.
A native beta is not a stable update feed. This document replaces the
earlier plan; do not interpret source implementation as phone acceptance.

## Player flow

Open Options → Game → **Cập nhật game**. The client checks once after startup;
o network/no published release is quiet and leaves offline play and LAN available.
A newer signed version is offered at a safe town screen. The player chooses to
download, then install/restart. Updates never start during a run, co-op activity
or unclaimed reward. Save.flush must finish before installation.

PC must be opened with VotriValley.exe. It waits for Game.exe to exit, verifies
RSA-3072/SHA-256 metadata plus package length/hash, stages the complete native
client in versions/, and atomically switches current.json. The previous version
is retained. Startup acknowledgement is written only after the native World node
is ready; an early startup exit can revert to the previous version. A still-running
slow game is never killed. Manual rollback is available in the menu. Interrupted
downloads can be retried; complete verified downloads are reused, partial downloads
restart from zero (no HTTP range resume).

Android downloads the signed APK and checks its package ID and increasing
versionCode before handing it to the system installer through the official
FileProvider. The user may need to enable installation from this app and confirm
**Cập nhật**. This is not silent installation. Android enforces compatible APK
signing; never tell a player to uninstall to resolve a signing mismatch. Android
has no PC-style downgrade/rollback. Built-in Godot AndroidRuntime/JavaClassWrapper
is used, without a third-party updater plugin or matchmaking service.

Existing builds without the updater require one initial installation of a build
containing it. This does not retrofit old installations remotely.

## Save and signing boundaries

Keep native user namespace VotriValley/MidgardSVVMVPPreview, existing profile names,
Android package com.votrivalley.midgardsvvoffline, and the installed Android signing
identity. Do not rename profiles or copy save files into application packages.
The local PC preview uses the existing isolated play-preview-user directory;
it does not migrate or modify an unrelated installed player's profile.

config/client-update-public.pem and .xml are the public trust anchors. The local
private release key is only in ignored work/client-updates/private/release.pem.
Back it up securely. Never commit it, print it, rotate it casually, or borrow a
PKMSVV signing key. The SAME key is now provisioned as protected Actions secret
SVV_UPDATE_SIGNING_KEY_PEM for the owner-requested Cloud packaging workflow.
The APK signing key is a separate identity, retained as SVV_ANDROID_KEYSTORE_B64.
The new workflow exports a release-template APK with that retained project key;
legacy helpers can still export debug tests. Confirm installed-phone compatibility
before promoting a beta to stable. See GITHUB_RELEASE_GUIDE.md.

## Reproduce and release later

Install Python cryptography for signing. Prepare the original client with the
usual install-original-assistant.py pipeline; it now applies patch-client-updates.py.
The authored addon, config and public PEM are included in the native export.
Set config/client-updates.json to an increasing sequence and version BEFORE export.
Android preset versionCode/versionName use that same config.

Export Windows as Game.exe + Game.pck into a dedicated directory. On Windows:

```powershell
python tools/build-native-update-package.py --game-dir work/client-updates/native-export --output work/client-updates/PC-Preview --key work/client-updates/private/release.pem --user-home work/wave43/play-preview-user
```

For distribution, omit --user-home so normal installed save paths are used.
Never distribute a marker pointing to a developer's absolute QA path. The builder
creates the launcher, ZIP, signed envelope and initial version pointer; it does
not upload anything. The launcher itself is a stable bootstrap; changing its
trust anchor/protocol requires a separately reviewed bootstrap update.

After Android export, sign its update envelope with client-update-release.py sign
using --platform android, the same sequence/version as the APK, --package the APK,
--key the private release key, --output updates-android.json and --url its final
HTTPS release URL. For Windows use windows-game.zip and updates-windows.json.
The package builder's default URL targets tag native-client-<sequence>.

Only AFTER owner approval, publish the exact tested packages and signed envelopes
to the approved stable GitHub release. The client reads releases/latest/download/
updates-windows.json or updates-android.json in ronvotri/rag-svv. A draft/prerelease
is not the stable feed. Until this release exists, the check may return 404 and
play remains available. No original login/service/updater is enabled.

## Local standalone PC preview

Open work/client-updates/PC-Preview/VotriValley.exe. This is a real exported
Windows client, not a Godot editor launch. Initial signed package installation
succeeded using the pinned release identity. Actual UI was opened through the
launcher, Prontera loaded, and Options → Game → Cập nhật game displayed version
0.2.13-vv43-preview1 and the no-release/offline message. Startup acknowledgement
was consumed, with no update-error.txt. The player preview save directory remains
work/wave43/play-preview-user. Package SHA-256 and size are in
CLIENT_UPDATE_QA_WAVE43.json. This does not prove an old installed build/save
upgrade or a real remote version-to-version game download; those remain acceptance.

## Evidence and remaining acceptance

- Actual compiled .NET launcher with a tiny native fixture: 14 checks passed,
  including signed install, wait/restart, downgrade rejection, rollback and update
  after rollback, invalid signatures, truncated ZIP, traversal/protected paths,
  unchanged pointer after rejection and an unchanged save canary.
  Local report: work/client-updates/qa-cb578ddd57/report.json.
  The same fixture can run in GitHub Actions via native-client-updater-qa.yml
  (manual dispatch or updater pull request; no real signing key or publish).
- Godot 4.7.2 native updater node and manifest: 12 checks passed for valid/invalid
  signatures, platform, completed/partial download, offline idle and safe-world
  install guard. Local log: work/client-updates/manifest-qa/result.log.
- Existing relevant export/save-portability unit checks: 16 passed.
- The fixture save canary is NOT a real encrypted-save migration test. Actual
  old-installed-build → new-installed-build save preservation still needs acceptance.
- Android bridge parses on PC and the official APK FileProvider paths were checked;
  no physical Android installation/update has been tested. No local JDK/SDK or
  connected phone was available at implementation time. Do not claim phone-ready.

References: [Godot AndroidRuntime](https://docs.godotengine.org/en/latest/tutorials/platform/android/javaclasswrapper_and_androidruntimeplugin.html),
[Android FileProvider](https://developer.android.com/reference/androidx/core/content/FileProvider),
[Android app signing](https://developer.android.com/studio/publish/app-signing).
