# Exec Room for Mac

A Mac app for [Exec Room](https://github.com/ANDRS-Projects/exec-room): install it and start your
room from the Dock or the menu bar, without a terminal.

## Download

**[Download the latest version](https://github.com/ANDRS-Projects/exec-room-mac/releases/latest)**
(`Exec-Room-<version>.dmg`, about 45 MB). For Macs with Apple silicon (M1 or later), macOS 13 or later.
On an Intel Mac, or to run your own copy of Exec Room's code, use a [launcher](#a-launcher-for-your-own-clone)
instead.

1. **Install Claude Code** first, if you haven't: see the
   [Claude Code docs](https://code.claude.com/docs). The app runs Claude Code; it doesn't include it.
2. **Open the downloaded file** and drag **Exec Room** onto **Applications**.
3. **Open Exec Room** from Applications. The first time, macOS asks whether to open an app downloaded
   from the internet; it names ANDRS Projects Europe B.V. as the developer and says Apple checked it.
   Click **Open**.
4. **Answer two questions:** where agents work, and whether they run on your Claude plan or on an
   Anthropic API key. The room then opens in its own window. If Claude Code isn't signed in yet, the
   page has a **Sign in to Claude** button.

The app is signed by ANDRS Projects Europe B.V. and notarised by Apple. Each release lists the
SHA-256 of its download, so you can check it with `shasum -a 256 Exec-Room-<version>.dmg`.
**Updating:** from version 0.1.2 on, Exec Room checks for a new version once a day and asks before installing
(or choose **Check for Updates…** in its menu). Installing quits the app, which stops the room and every agent run
first, and opens the new version. Updates are signed with Exec Room's own update key, and the app installs nothing
that isn't. Your rooms, chats and settings stay, since they live outside the app. On 0.1.0 or 0.1.1, download 0.1.2
once by hand: quit Exec Room and drag the new version onto Applications.

## What it does

- An app in the Dock and the menu bar. Starting it starts your room and opens it in its own window
  (Safari's engine, no tabs or address bar); clicking the Dock icon brings the window back. Closing
  the window leaves the room running; **Open in Browser** is in the menu. Links that leave the room
  (Connect sign-ins, Notion pages, GitHub, mail drafts) open in your browser or mail app, and a
  Connect sign-in finished there shows up in the window by itself. The same menu is in the menu bar icon, the app menu (top
  left) and on the Dock icon (right-click), since a full menu bar on a MacBook hides icons behind the
  camera notch.
- **First start** asks two things:
  1. **Where agents work.** Agents start in this folder and save their drafts in its `drafts`
     folder. Suggested: `~/Documents/Exec Room`. Every agent can read what's in it, so use a folder
     for Exec Room only. Your home folder and `~/Library` are refused.
  2. **How agents are paid for.** Your Claude plan (Claude Code's own sign-in; the room's page has
     a **Sign in to Claude** button, and the app never sees your sign-in), or an Anthropic API key,
     paid per use with a limit per run and per day. The key is kept in your Mac's Keychain and
     handed only to the agent runs.
- **The menu:** whether the room is running, **Show Room Window**, **Open in Browser**, **Show Log**, **Check for
  Updates…**, **Change Work Folder…**, **Start Over…**, **Pay With** (plan or key) and **Quit Exec Room**. Changing
  the folder or how you pay restarts the room and asks first, since agents that are working stop.
- **Quit stops the room and every agent run.** If the app was force-quit and left its room running,
  the next start stops that room first, so nothing keeps running unseen.
- If the room can't start (no work folder, a folder it refuses, the port in use), the app shows the
  room's own reason, and **Show Log** opens the full output.
- It carries its own Node.js (from nodejs.org) and a fixed commit of Exec Room, so you don't need
  Homebrew or a terminal. It does **not** include Claude Code: you install Claude Code yourself.
- Apple silicon only, macOS 13 or later.

The room itself, its agents and its security rules are those of Exec Room. This repository holds
only the app around it and the scripts that build it.

## Where things are

| What | Where |
|---|---|
| The room's settings and data (chats, rooms, job log) | `~/Library/Application Support/Exec Room` |
| The room's output | `~/Library/Logs/Exec Room/room.log` (the previous start's in `room.previous.log`) |
| The work folder and drafts | the folder you chose (shown in the menu) |
| The API key, if you use one | your Keychain, item "Exec Room: Anthropic API key" |
| The app's own choices | `defaults read nu.andrs.exec-room` |

The room uses port 4179, the same as Exec Room started from a clone, so only one of the two can run
at a time. To give the app another port: `defaults write nu.andrs.exec-room port 4191`. Connect
sign-ins (Notion, Resend and the like) are tied to the port they were made on.

## Building it

You need an Apple silicon Mac with Xcode's command line tools (`xcode-select --install`), an
unpacked Node.js build for Apple silicon from [nodejs.org](https://nodejs.org/en/download) at the
version in [`exec-room.ref`](exec-room.ref), and a clone of Exec Room:

```bash
NODE_DIR=~/Downloads/node-v22.23.5-darwin-arm64 EXEC_ROOM_DIR=~/exec-room scripts/build-app.sh
```

The app is written to `build/Exec Room.app` (about 120 MB), signed only for your own Mac unless
`SIGN_ID` names a Developer ID certificate (see Releasing).
Every pull request is built the same way on one of GitHub's Macs (the **Build (macOS)** check), which
also starts the room inside the built app once. `exec-room.ref` pins the app's version, the Exec Room commit and the Node.js version; the script
refuses a Node that isn't the official build or isn't that version.

## Removing Exec Room

Deleting the app from Applications removes only the app: your rooms, chats and settings stay, so a new copy picks
up where you left off. To start fresh, choose **Start Over…** in the menu: it moves the room's settings, data and
log to the Trash, deletes a saved API key and the app's preferences, and starts again with the first-start
questions. Your work folder stays unless you tick the box.

To remove Exec Room completely by hand:

| What | Where |
|---|---|
| The app | `/Applications/Exec Room.app` |
| Rooms, chats, agents, connections, settings | `~/Library/Application Support/Exec Room` |
| The room's output | `~/Library/Logs/Exec Room` |
| The app's preferences | `defaults delete nu.andrs.exec-room` |
| A saved API key | Keychain Access, item "Exec Room: Anthropic API key" |
| The window's stored page data | `~/Library/WebKit/nu.andrs.exec-room` and `~/Library/HTTPStorages/nu.andrs.exec-room` |
| Your work folder and drafts | the folder you chose (yours to keep or delete) |

Claude Code is a separate program; removing Exec Room leaves it as it is.

## A launcher for your own clone

The downloadable app is the easiest way to run Exec Room, but it can't be used everywhere:

- **Intel Macs.** The app is for Apple silicon only. It brings its own copy of Node.js, and a version that also
  runs on Intel would roughly double the download for everyone.
- **Your own code.** The app runs a fixed Exec Room release. If you change the room's code (as a contributor, or in a
  fork with your own agents and adjustments), or want the newest code before it is released, you run a clone.
- **macOS before 13, Linux and Windows.** There is no app; run Exec Room from a clone with `npm run room` (see the
  [Exec Room README](https://github.com/ANDRS-Projects/exec-room#quick-start)). A launcher needs macOS 13 too.

On a Mac, a launcher gives a clone what the app gives its own copy: a window, a Dock icon, the menu, **Show Log** for
what the room prints at start-up, and **Quit** that stops the room and every agent run. It runs whatever is checked
out in your clone, with the clone's own settings, data and port, and asks no first-start questions. After pulling
changes, Quit and open it again.

You need a clone of [Exec Room](https://github.com/ANDRS-Projects/exec-room) with `npm install` done, Node.js 22 or
later ([nodejs.org](https://nodejs.org/en/download) or Homebrew), Xcode's command line tools to build the launcher
(`xcode-select --install`), and [Claude Code](https://code.claude.com/docs). Then, in a clone of this repository:

```bash
NAME="Exec Room (mine)" CODE_DIR=~/exec-room scripts/build-launcher.sh
```

It is built for your Mac's own processor (Apple silicon or Intel) and runs natively, never through Rosetta. It uses
the `node` on your PATH (set `NODE` to choose another) and is written to `build/<NAME>.app`; move it to
Applications. It names a folder and a Node on your Mac, so it stays on the Mac it was built on, and it never updates
itself. Its icon (the mark in cream with a navy border and a folder badge), name and id keep it apart from the
downloadable app, so both can be installed; to run both at once, give one another port (`defaults write <its id>
port 4191`). Don't run a launcher and `npm run room` in the same clone at the same time.

## Releasing

`scripts/release.sh` builds the download: the app signed with a Developer ID and notarised by Apple,
inside a signed and notarised disk image, `dist/Exec-Room-<version>.dmg`, with its SHA-256. It needs,
once per Mac:

1. **A "Developer ID Application" certificate** in your Keychain. Only the Apple Developer account
   holder can make one: in Keychain Access, Certificate Assistant → Request a Certificate From a
   Certificate Authority (saved to disk), then upload that request at
   [developer.apple.com](https://developer.apple.com/account/resources/certificates/list) → Certificates
   → + → Developer ID Application, and open the certificate you download. If `security find-identity -v -p codesigning` doesn't list
   it as valid, Apple's in-between certificate is missing (Xcode normally installs it): import
   "Developer ID - G2" from [Apple's certificate page](https://www.apple.com/certificateauthority/).
2. **A notarisation sign-in** saved in the Keychain as `exec-room`, with an App Store Connect API key
   (Users and Access → Integrations → Team Keys, role Developer):
   `xcrun notarytool store-credentials exec-room --key <AuthKey_….p8> --key-id <key id> --issuer <issuer id>`.
3. **The update key**, which signs each update ([Sparkle](https://sparkle-project.org)), saved in the Keychain as
   `exec-room`. It was made once with Sparkle's `bin/generate_keys --account exec-room`; its public half is
   `SUPublicEDKey` in `Resources/Info.plist`. On another Mac, import it from its backup with
   `generate_keys --account exec-room -f <file>`. **Keep a backup** (`generate_keys --account exec-room -x <file>`, then
   into a password manager): without it no installed app can be updated any more.
4. **Sparkle's tools**: the `bin/` folder of the [Sparkle release](https://github.com/sparkle-project/Sparkle/releases)
   that `Package.resolved` pins, given as `SPARKLE_BIN`.

Then:

```bash
SIGN_ID="Developer ID Application: <name> (<team id>)" SPARKLE_BIN=… NODE_DIR=… EXEC_ROOM_DIR=… scripts/release.sh
```

It also writes `dist/appcast.xml`, Sparkle's update list for this release (`scripts/appcast.sh`). To publish:
`gh release create v<version> dist/Exec-Room-<version>.dmg dist/Exec-Room-<version>.dmg.sha256 dist/appcast.xml`
(with the release notes), after the version and the pinned Exec Room release in `exec-room.ref` are merged. Apps
read the update list of the latest release, so a release is offered to everyone as soon as it is published.

Apple checks every program inside; each of the two submissions (the app, then the disk image) can
take a few minutes, and a refusal prints Apple's reasons. Node is signed again with only what its
JavaScript engine needs ([`Resources/node.entitlements`](Resources/node.entitlements)): its own
signature also allows debugging, which notarisation refuses. The icon is the room's own mark
(`public/mark.svg` at the pinned commit).

## License

AGPL-3.0-only, the same as Exec Room, with a commercial license offered alongside it: see
[LICENSE](LICENSE).
