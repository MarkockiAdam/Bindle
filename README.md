# Bindle

A simpler, faster Finder. Native SwiftUI, no dependencies, about 3,200 lines.

It looks like paper: warm paper and ink by day, espresso and amber by night (the moon in the sidebar, or **View › Appearance**). Every folder has its own colour, and Bindle's little folder face turns up when a folder is empty, a copy is running, or something just happened. All colours and the folder drawing live in `Sources/One/Paper.swift`; the design is in `Design/PLAN.md`.

New windows open on **Home**: a greeting, one search for everything, the files you had open, your main places, free space and Clean Up.

```sh
./build.sh run    # builds Bindle.app here and opens it
```

Search uses the Spotlight index macOS already keeps for every disk, so results are instant with no indexing of its own.

## Keys

| Key | Does |
| --- | --- |
| ⌃⇧Space | From any app: bring Bindle forward with search open (esc hands you back) |
| ⌘K / ⌘F | Search every disk; type `/` or `~` to jump to a path |
| Plain English | `pdfs from last week over 5 mb in downloads`, `big videos`, `invoice xlsx since march`. Understood parts show as chips; click × to drop one |
| ⌘T · ⌥⌘↓ / ⌘-double-click | New tab · open folder in new tab |
| ↩ · ⌘↩ · ⌘Y (in search) | Open · show in its folder · preview |
| ↩ / double-click | Open |
| Space | Quick Look (arrows step through files) |
| ⌘[ ⌘] ⌘↑ | Back, forward, enclosing folder |
| ⇧⌘H D O L A I | Home, Desktop, Documents, Downloads, Applications, iCloud |
| ⌘1 / ⌘2 | List / grid |
| ⌘I | Info panel (with folder sizes) |
| Copies | Big copies and moves show a progress bar with time left and a Stop button. A stopped or failed copy leaves nothing half-written, and a move never deletes an original until all of it has arrived. Moves on the same disk are instant |
| ⌃⌘S | Save this window's tabs (and split panes) as a workspace. Reopen one from the Workspaces menu, or with ⌃1 to ⌃9 |
| ⌘D | Split view: two folders side by side. Tab switches pane, F5 copies and F6 moves the selection to the other pane |
| ⇧⌘K | Clean Up: exact duplicates, old installers, screenshots, stale downloads, large untouched files. Green cards are safe and pre-ticked; orange ones are your call |
| ⌘⌫ then ⌘Z | Trash, undo |
| ⇧⌘N · ⌘R | New folder · rename (right where the name is; ↩ keeps it, esc cancels) |
| ⌘C / ⌘V | Copy / paste files |
| ⌥⌘C | Copy path |
| ⌃⌘T | Pin folder to sidebar (or drag it there) |
| ⌥⌘T | Open Terminal here |
| ⇧⌘. | Show hidden files |
| Type letters | Jump to a name |

Bindle must be running for the shortcut to work: turn on **Bindle › Open at Login**. Change the shortcut under **Bindle › Search From Any App** (⇧⌘Space is taken by Spotlight).

Drop files into a window, or onto a folder in it or in the sidebar (its flap opens to take them), to move them there (copy across disks, or hold ⌥ to copy). A folder can't be dropped into itself.

The icon is drawn in code: Bindle's folder character on warm paper. `swift Icon/make-icon.swift` rebuilds `Icon/Bindle.icns` (preview in `Icon/previews/paper.png`), then `./build.sh`. The accent colour that macOS uses for selection and focus lives in `Assets.xcassets`, compiled by `./build.sh`.
