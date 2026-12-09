# One: design plan

Goal: a Finder you *want* to open. Beautiful, obvious, simple, with motion that explains what happened. It needs a personality strong enough that the app icon can later be drawn from it.

## What the references taught us

| Reference | What to take | What to leave |
| --- | --- | --- |
| Helumi | Calm light canvas, grouped capsule toolbar buttons, size under every name, a breadcrumb with icons | Grey folders: too quiet to have a personality |
| Zlurp | A face on the icon gives the whole product a character; the radial "drop it here" menu | A one-trick UI |
| Homy | Starts at **Home**: a greeting, one plain-English search, shelves for Images/Videos/Docs, Clean Up as big numbers you can act on | Monospace labels on cards (busy) |
| FileOS | Coloured folders with a glyph, metadata in the accent colour (`31 items`, `2,880×1,800`), a Home with widgets | Purple-on-black marketing gloss |
| "A new folder should find its place" (video) | Glass panels over the wallpaper. A new folder is typed inline, then **slides into its sorted place** while the rows part. Big folder header with a one-line summary ("14 files and 4 folders, updated 2 hours ago") | |
| "Animations" (video) | Big tactile folders whose **lid lifts on hover**, files **dropped into** a folder (it opens, a badge counts), grouping by Today / This week / Earlier, grid ↔ list as a **staggered morph**, one tint for the whole app | |

The common thread: **folders are objects, not icons**; every number you'd want is already under the name; the app tells you what it understood and what just happened.

## Principles (each one is a test we can apply)

1. **One thing per screen.** Every view has one obvious primary action. If two things compete, one goes into a menu.
2. **Information under the name, never in a column you have to read across.** `12 items`, `PDF · 4.2 MB`, `2,880 × 1,800`, `02:37`.
3. **Say it like a person.** "Today 18:49", "iCloud Drive › Terra", "14 files and 4 folders, updated 2 hours ago". Never `~/Library/Mobile Documents/com~apple~CloudDocs`.
4. **Motion explains cause and effect.** Something moves only to show where it came from or where it went: a new folder slides into its place, a dropped file falls into its folder, a deleted file leaves toward the Trash. No decorative motion on anything you do 100 times a day (keyboard navigation, opening search, switching views by key).
5. **Emil's numbers.** UI motion under 300 ms; entrances ease-out `cubic-bezier(0.23,1,0.32,1)`; never ease-in; press = scale 0.97; nothing appears from scale 0 (start at 0.95 + opacity); springs (bounce ≤ 0.2) for anything you can interrupt; Reduce Motion swaps movement for opacity.
6. **Personality lives in three places only:** the folder object, the tint, and the voice of the copy. Everything else stays quiet and native.
7. **Ponytail for the code.** Native SwiftUI first: materials and Liquid Glass, `matchedGeometryEffect`, `PhaseAnimator`, `.symbolEffect`. Custom drawing only for the folder object. No dependencies.

## The three directions

Each is a full direction for the whole app, not a skin. They differ on a named axis.

### 1. Lagoon: depth and light
*Axis: material.* Glass panels float over your wallpaper; colour comes from what's behind the window and from per-folder hues. Big folder header ("Board decks · 14 files and 4 folders, updated 2 hours ago"), subfolders as a row of cards, files as a calm list with a second line ("Slides, 24 pages").
- **Signature motion:** the window settles in from a soft blur; *New Folder* is typed inline and the folder slides into its sorted place while the rows part; selection glides between rows.
- **Wins when:** you want One to feel like the most "Apple" app on your Mac. Cheapest to build: macOS 26 Liquid Glass does most of it.
- **Costs:** the least personality of the three; depends on a nice wallpaper.

### 2. Tactile: folders you can touch
*Axis: objects and play.* Dark room, big custom folders in **one tint you choose** (mint by default), paper sheets peeking out. Items grouped Today / This week / Earlier. Metadata in the tint.
- **Signature motion:** the lid lifts and the papers rise on hover; drag a file onto a folder and it opens, swallows the file, the count ticks up with a small bounce; grid ↔ list morphs with a stagger; changing the tint sweeps across the folders.
- **Wins when:** you want people to *show* One to friends. Strongest identity; the icon writes itself (the tinted folder).
- **Costs:** the custom folder renderer plus the most animation code; dark-first.

### 3. Paper: a friendly home
*Axis: editorial calm, home first.* Light, warm, generous. One opens on **Home**: a greeting in a serif ("Good evening, Adam"), one big plain-English search with example chips, shelves (Images, Videos, Documents) showing real thumbnails, Clean Up as big numbers. The One folder character (from the current icon) shows up in empty states and toasts.
- **Signature motion:** shelves rise in a short stagger on Home; search chips pop in as words are understood; Clean Up numbers count down as space is freed; toasts slide up with the character.
- **Wins when:** you want One to feel like a friend who knows where everything is. Best for the plain-English search we already have.
- **Costs:** Home is a new screen to build; the serif (New York, built into macOS) must be used sparingly.

## After you pick one

1. **Design tokens** in one Swift file: tint, surfaces, radii (window 14, card 12, row 8), spacing (4/8/12/16/24), type ramp, the two motion curves. Nothing else hard-codes a colour or a duration.
2. **The folder object** (or glass card, for Lagoon): one SwiftUI view with its states (rest, hover, drop target, selected).
3. **Main window:** sidebar, header with summary, grid, list, status bar, rebuilt on the tokens.
4. **Signature motions** for the chosen direction, each with Reduce Motion handled.
5. **Search, Info panel, Clean Up, toasts** restyled.
6. **App icon** redrawn from the chosen direction's folder object and tint.
7. **DESIGN.md** with the rules you confirmed, so later work stays on style.

Each step ends with the app running and a screenshot compared against the showcase.

## Decision (9 Dec 2026): Paper, v2

You picked **Paper** and asked for it to lean toward the Calder layout plus a dark mode. v2 on the canvas:

- **Window:** a translucent glass sidebar over the wallpaper, and the content on an opaque paper pane inset 8 pt (as in Calder).
- **Sidebar:** the One character and name, search (⌘K), Home / Recents / Shared, a **Folders** tree (A to Z, disclosure, counts, files inside an open folder), + New folder, and you with free space and the light/dark switch at the bottom.
- **Folder view:** breadcrumb, big folder and serif title, one-line summary ("7 files and 4 folders, updated 2 hours ago"), subfolder cards whose lid lifts on hover, files with a second line, owner avatar, modified date and size.
- **Home** stays: greeting, plain-English search with "Understood" chips, shelves, Clean Up.
- **Dark mode:** warm espresso, not grey. Pane `#1B1714`, text `#F3ECE3`, secondary `#B3A597`, accent amber `#F2B84B`; light accent terracotta `#A94F27`. Folder hues stay but darken. A theme change crossfades over 450 ms (rare action), and the wallpaper turns from a misty meadow to dusk.
- **Signature motion ("whimsy", from the notes-app reference):** selected rows lift into a tilted **pile** with a count badge that follows the pointer. The rows left behind become empty slots. A folder you hover opens its lid and says "Move to X". On drop the pile shrinks into the folder, the empty slots close up, and the folder gulps (scale 1.25 → 1) while its count ticks up. Then a toast with the character and Undo.
- **SwiftUI mapping:**
  - pile: `.draggable` with a custom preview view
  - lid: the folder `Shape` with `rotation3DEffect` on `.dropDestination(isTargeted:)`
  - closing slots: `withAnimation(.spring(duration: 0.3, bounce: 0.1))` removal
  - gulp: `.symbolEffect`-style `PhaseAnimator`
  - theme: a `ColorScheme`-driven token set
