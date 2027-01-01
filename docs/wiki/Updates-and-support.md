# Updates and support

## Updating the Android app

Each release is an APK attached to a [GitHub release](https://github.com/aaronified/lexodle/releases).
It is for ARM devices, 32 and 64-bit; it has no x86_64 code.
In the settings (Android only; the web page is always the latest) the **updates** sheet shows the
version and has:

- **check for updates**: asks GitHub's releases API for the newest release (one request, no account).
  It reads the tag as dotted numbers and compares it with this build's version number by number.
  A newest release without its APK reads as up to date, since the file is uploaded a minute after
  the release appears.
- **update**: appears when a newer version exists. It checks again first (for the newest version and
  its checksum), downloads the APK into the app's own storage (no storage permission), checks the
  SHA-256 GitHub gives for it, and opens Android's installer. If Android has not allowed lexodle to
  install apps, it says to turn on "Install unknown apps" for it, then try again. A download can be
  cancelled, and one that goes quiet for a minute counts as failed.
  The download is kept: if Android's installer is closed, **install** opens it again on the same file
  (when its checksum matches GitHub's) with no second download.
- **check automatically**: on unless you switch it off. The app looks each time it opens, remembers
  what it found, and says in a toast when a newer version is out, with an underlined link that
  saves a backup and downloads it. Each check is one request to GitHub.

Releases are built by a workflow when a version tag like `v0.1.2` is pushed (or when it is run by hand
from the Actions tab with a version such as `0.1.5`, which makes the tag on `main` first), and signed with the
release key held in repository secrets. The tag is the version: the workflow writes it into
`app/pubspec.yaml` and the app's version constant before building, and records it in `main` afterwards,
so nothing is bumped by hand. A
build signed with a different key cannot be updated over one signed with another.

## Backups around an update

Before it installs, the update button saves a backup of everything the backup holds (see [Offline and privacy](Offline-and-privacy)) by itself: a copy in the app's own
memory (kept through an update, newest five kept) and, unless you turn it off with "also back up to
downloads", a copy in your Downloads folder, which survives anything, even uninstalling. The files are
named `lexodle-backup-update-v<version>-<date>-<hhmm>.json`. If no copy at all could be saved, nothing
is installed until you press update a second time. The first start of a new version also keeps a copy
of what it found, in the app's memory.

In settings, under backup, **save a backup to downloads** does the same on demand, and **restore the
latest automatic backup** brings back the newest copy kept in the app's memory (after asking, like any
restore). To restore from a copy in Downloads, use **upload** and pick the file. The Downloads copy
needs Android 10 or later (no permission is asked). The web app has no such button: there,
**download** is the one way to save a backup, as a browser download.

## Support

**No accessibility or gameplay feature will ever be behind a paywall. And there will never be any ads.**

The GitHub version is free, customisation included. Only the Play Store app will charge, once, to
unlock customisation (tile styles and textures).

Lexodle is free and has no ads. The settings have a **support lexodle** sheet with a UPI ID
(copy it), its QR code (scan it from any UPI app) and a button that opens a UPI app with the payee
filled in; the amount is up to you. The app sends nothing: the code is drawn once by
`app/tools/make_donate_qr.py` and bundled.
