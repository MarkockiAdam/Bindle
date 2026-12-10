# Bindle onboarding

Shown once, the first time Bindle opens. It can be replayed any time from Help › Welcome to Bindle.
Five short pages on a paper card over the app, with dots to show progress. Back and Continue move between
pages, and "Skip" is always available. Each page has one job.

## Principles
- **Short.** A minute from start to finish. Every page can be skipped, and nothing breaks if you skip it.
- **Show, don't list.** Each feature appears as a small card with its shortcut, not as a paragraph.
- **Ask for permissions only with a reason.** Each request says what it unlocks, in plain words. Nothing pops up
  later by surprise.
- **Honest about Finder.** macOS keeps Finder running for the Desktop and the Trash. Bindle takes over
  everywhere it's allowed to, and says so.
- **Motion that delights once.** Onboarding is rare, so it can animate more than daily actions: pages slide
  and fade (ease-out, 0.3 s), and the feature cards stagger in. With Reduce Motion on, they only fade.

## Pages
1. **Welcome.** The mascot, "Meet Bindle", and one line: a calmer, faster Finder for your Mac.
   Button: Get started.
2. **What it does.** Four cards:
   - Search everything (⌘K, or ⌃⇧Space from any app), in plain English: "pdfs from this week".
   - Two folders side by side (⌘D), and tabs (⌘T).
   - Clean Up finds duplicates and forgotten installers, and nothing goes without your say-so.
   - Home: recent files and your places, the moment Bindle opens.
3. **Permissions.** Each row has a live status and an Allow button:
   - **Desktop, Documents and Downloads.** Asks macOS's three prompts now, together, instead of at random later.
   - **Full Disk Access** (recommended). Every file on every disk, including Library and other drives.
     Opens the right page in System Settings, and the row turns green when you come back.
   - A line about privacy: Bindle never sends your files anywhere, and search uses the Spotlight index that
     macOS already keeps.
4. **How to use it.** The ten shortcuts that matter, as key caps: search, search from any app, split view,
   new tab, Quick Look, rename, trash and undo, back, enclosing folder, Clean Up.
5. **Make it your Finder.** Toggles:
   - **Open folders in Bindle.** Makes Bindle the default app for folders, so folders opened from other apps,
     Terminal (`open .`) and Spotlight open in Bindle. Turning it off hands folders back to Finder.
   - **Open at login**, so Bindle is always ready.
   - **Search from any app** with the hotkey of your choice.
   - A tip: keep Bindle in the Dock (right-click its icon › Options › Keep in Dock).
   - The honest note: Finder still runs the Desktop and the Trash.
   Button: Start using Bindle.

## What it takes in the code
- `Onboarding.swift`: the pages, shown over the first window when `welcomed` is below the current version.
- Info.plist declares that Bindle can open folders, and `AppDelegate` opens each folder it's sent in a window.
  Without this, the default-app toggle would send folders to an app that ignores them.
- Permission checks: reading each folder (off the main thread, since macOS's prompt blocks) and probing
  a file only Full Disk Access can read.
- Help › Welcome to Bindle replays it.

## Replace Finder (0.3)
One switch replaces the 0.2 "Open folders in Bindle" toggle, which never took effect: macOS 27 refuses any change
to the default app for folders (paramErr), and disks can be changed but not handed back to Finder without a dialog.
- "Show in Finder": the NSFileViewer setting points at Bindle; apps send the file as an open, and Bindle shows it selected.
- Folders from Terminal, Spotlight and other apps: Finder opens them, Bindle asks Finder (Automation permission) for its
  folder windows, opens them itself and closes Finder's. The Trash and Finder's own windows (Get Info, copies) stay.
- Finder is quit while Bindle runs, and started again when Bindle quits or the switch goes off.
- Finder's Dock icon stays: removing it needs System Integrity Protection off.
