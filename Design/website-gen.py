import os, re
OUT = "/Volumes/T9/One Finder/website"

FACE = ('<svg viewBox="0 0 40 34" aria-hidden="true" class="face"><path d="M2 6Q2 2 6 2H16L20 6H34Q38 6 38 10V28Q38 32 34 32H6Q2 32 2 28Z" fill="#F2B84B"/>'
        '<ellipse class="eye" cx="14" cy="18" rx="2.2" ry="2.2" fill="#2B2420"/><ellipse class="eye" cx="26" cy="18" rx="2.2" ry="2.2" fill="#2B2420"/>'
        '<path d="M16 23Q20 26 24 23" stroke="#2B2420" stroke-width="1.6" stroke-linecap="round" fill="none"/></svg>')
MOON = '<svg class="moon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z"/></svg>'
SUN = '<svg class="sun" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="4.5"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>'
SEARCH = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" aria-hidden="true"><circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L21 21"/></svg>'
ARROWS = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 6l-6 6 6 6M15 6l6 6-6 6"/></svg>'

SITE = "https://markockiadam.github.io/Bindle/"  # absolute base for share-card tags

def folder(h):
    return f'<div class="folder" style="--h:{h}" aria-hidden="true"><div class="back"></div><div class="sheet"></div><div class="front"></div></div>'

def page(path, title, desc, body, cur, script=False):
    up = "../" if "/" in path else ""
    def nav(href, label, key, cls=""):
        c = ' aria-current="page"' if key == cur else ""
        k = f' class="{cls}"' if cls else ""
        return f'<a href="{up}{href}"{c}{k}>{label}</a>'
    html = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Bindle">
<meta property="og:url" content="{SITE}{'' if path == 'index.html' else path}">
<meta property="og:image" content="{SITE}assets/og.png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Meet your new Finder: Bindle. The Bindle window, half in light mode and half in dark.">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{title}">
<meta name="twitter:description" content="{desc}">
<meta name="twitter:image" content="{SITE}assets/og.png">
<meta name="twitter:image:alt" content="Meet your new Finder: Bindle. The Bindle window, half in light mode and half in dark.">
<meta name="theme-color" content="#FBF8F3" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#1B1714" media="(prefers-color-scheme: dark)">
<link rel="icon" href="{up}assets/favicon.png">
<link rel="apple-touch-icon" href="{up}assets/icon.png">
<link rel="stylesheet" href="{up}assets/style.css">
<script src="{up}assets/theme.js"></script>
</head>
<body>
<header class="bar"><div class="wrap"><div class="bar-in">
  <a class="brand" href="{up}index.html" aria-label="Bindle, home">{FACE}Bindle</a>
  <nav aria-label="Main">
    {nav("index.html#features","Features","features","wide")}
    {nav("docs/index.html","Docs","docs")}
    {nav("faq.html","Q&amp;A","faq","wide")}
    {nav("changelog.html","Changelog","changelog","wide")}
    <button class="theme" type="button" aria-label="Switch theme">{MOON}{SUN}</button>
  </nav>
</div></div></header>
<main>
{body}
</main>
<footer><div class="wrap">
  <span>Bindle · a simpler, faster Finder for macOS</span>
  <span class="links"><a href="{up}docs/index.html">Docs</a><a href="{up}docs/search.html">Search</a><a href="{up}docs/shortcuts.html">Shortcuts</a><a href="{up}faq.html">Q&amp;A</a><a href="{up}changelog.html">Changelog</a></span>
</div></footer>
{f'<script src="{up}assets/main.js" defer></script>' if script else f'<script src="{up}assets/main.js" defer></script>'}
</body>
</html>
'''
    full = os.path.join(OUT, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    open(full, "w").write(html)

def pair(name, alt, eager=False):
    lz = "" if eager else ' loading="lazy"'
    return (f'<img class="only-light" src="assets/{name}-light.png" width="1200" height="812" alt="{alt}"{lz}>'
            f'<img class="only-dark" src="assets/{name}-dark.png" width="1200" height="812" alt="{alt}, in dark mode" loading="lazy">')

queries = ["photos from last month", "big videos in downloads", "pdfs from this week", "invoice xlsx since march", "screenshots older than 30 days",
           "presentations on the t9 drive", "songs from 2024", "recent spreadsheets", "folders named taxes", "archives over 1 gb", "/ ~/Documents", "pdfs from last week over 5 mb in downloads"]
def track(items, rev=False):
    chips = "".join(f'<span class="chip"><i>›</i>{q}</span>' for q in items)
    return f'<div class="track{" rev" if rev else ""}" aria-hidden="true">{chips}{chips}</div>'

features = [
    (205, "Search", "Every disk, instantly", "Built on the Spotlight index your Mac already keeps. Nothing to index, nothing running in the background."),
    (28, "Plain English", "Say it like a person", "“big videos in downloads”. What Bindle understood shows up as chips you can drop with a click."),
    (140, "Clean Up", "Space back, safely", "Duplicates, old installers, stale downloads. Green is safe, orange is your call, and Undo always works."),
    (265, "Split view", "Two folders, side by side", "<kbd>⌘D</kbd> splits the window. <kbd>F5</kbd> copies and <kbd>F6</kbd> moves to the other pane."),
    (45, "Copies", "Nothing half-written", "Progress with time left and a Stop button. A move never deletes an original until all of it has arrived."),
    (330, "Workspaces", "Every project, one key", "Save a window’s tabs and panes with <kbd>⌃⌘S</kbd> and bring them back with <kbd>⌃1</kbd> to <kbd>⌃9</kbd>."),
    (175, "Everywhere", "<kbd>⌃⇧Space</kbd> from any app", "Bindle comes forward with search open. Press esc and you’re back where you were."),
    (350, "Folders", "Every folder has a colour", "And a lid that lifts when you drag something over it. Drop it in and it gulps."),
    (20, "Drag and drop", "Grab the whole selection", "Pick five files, drag one, and all five come along: into folders, other apps, or the Dock’s Trash."),
    (200, "Share", "AirDrop in two clicks", "Right-click › Share, or the toolbar button. AirDrop, Mail, Messages and Notes, for one file or fifty."),
    (100, "Finder basics", "Everything you reach for", "Open With, Get Info, Duplicate, Make Alias and Compress, right where you expect them."),
    (300, "Liquid Glass", "A page that floats", "One glass frame around a sheet of paper, frosted panels on macOS 26, and a translucent window if you like."),
]
routes = [("Terminal", "open ~/Projects"), ("Spotlight", "Downloads"), ("Show in Finder", "Invoice.pdf"), ("Any app", "Open folder…")]
rrows = "".join(f'<div class="rt" style="--i:{i}"><span class="src"><b>{a}</b><code>{b}</code></span><span class="arrow" aria-hidden="true">→</span><span class="to"><span class="to-b">Bindle</span><span class="to-f">Finder</span></span></div>' for i, (a, b) in enumerate(routes))
fcards = "".join(f'''<div class="card" data-reveal style="--d:{(i % 4) * 0.06:.2f}s">{folder(h)}<span class="tag">{tag}</span><h3>{t}</h3><p>{p}</p></div>''' for i, (h, tag, t, p) in enumerate(features))

finds = [
    ("Duplicates", "Byte-for-byte identical. The first copy is kept.", "📄", 205, "3.8", "safe", True),
    ("Installers", "Disk images and packages in Downloads.", "📦", 28, "2.4", "safe", True),
    ("Old screenshots", "On your Desktop, more than a month old.", "📸", 285, "0.9", "call", False),
    ("Old downloads", "Sat in Downloads for over three months.", "⬇️", 140, "1.6", "call", False),
    ("Large, untouched files", "Over 500 MB, unchanged in six months.", "🗄️", 45, "7.2", "call", False),
]
frows = "".join(f'''<label class="find" data-gb="{gb}"><input type="checkbox"{" checked" if on else ""} aria-label="{t}"><div class="ic" style="--h:{h}" aria-hidden="true">{ic}</div><div><b>{t}</b><span>{d} · {gb} GB</span></div><span class="who {who}">{"Safe" if who == "safe" else "Your call"}</span></label>''' for t, d, ic, h, gb, who, on in finds)

shortcuts = [("Search every disk", "<kbd>⌘K</kbd>"), ("From any app", "<kbd>⌃⇧Space</kbd>"), ("Clean Up", "<kbd>⇧⌘K</kbd>"),
             ("List / grid", "<kbd>⌘1</kbd> <kbd>⌘2</kbd>"), ("Quick Look", "<kbd>Space</kbd>"), ("Info, with folder sizes", "<kbd>⌘I</kbd>"),
             ("Split view", "<kbd>⌘D</kbd>"), ("Rename in place", "<kbd>⌘R</kbd>"), ("Trash, then undo", "<kbd>⌘⌫</kbd> <kbd>⌘Z</kbd>")]
srows = "".join(f"<div>{a}<span>{b}</span></div>" for a, b in shortcuts)

index = f'''
<div class="hero" id="top">
  <div class="wrap">
    <a class="pill" href="#drag" data-reveal><b>NEW</b>Drag to the Dock’s Trash, AirDrop from any folder <span aria-hidden="true">→</span></a>
    <h1 data-reveal style="--d:.06s" aria-label="Meet your new Finder: Bindle.">Meet your new <span class="strike">Finder</span><span class="l2"><span class="one">{FACE}<em class="it">Bindle.</em></span></span></h1>
    <p class="lede" data-reveal style="--d:.14s">A simpler, faster file browser for your Mac. Warm paper by day, espresso by night, one search for every disk, and a little folder that tells you what just happened.</p>
    <div class="actions" data-reveal style="--d:.2s">
      <a class="btn primary" id="download" href="https://github.com/MarkockiAdam/Bindle/releases/latest/download/Bindle.zip" download>Download for Mac <span class="arrow down" aria-hidden="true">↓</span></a>
    </div>
    <div class="meta" data-reveal style="--d:.26s"><span>Version 0.5 · 2.7 MB</span><span>macOS 15 or later</span><span>Apple silicon and Intel</span></div>
    <p class="dl-next" role="status" hidden>Downloading Bindle… Next, open <b>Bindle.zip</b> and drag Bindle to Applications. <a href="#get">How to install →</a></p>
    <div class="stage">
      <div class="window" data-tilt="26" data-from=".84">{pair("grid", "Bindle showing a folder called Studio as a grid of coloured folders", True)}</div>
    </div>
  </div>
</div>

<div class="marquee">
  <p class="label">Type it the way you’d say it</p>
  {track(queries[:6] + queries[6:])}
  {track(queries[6:] + queries[:6], True)}
</div>

<section id="search"><div class="wrap split">
  <div class="copy">
    <div class="eyebrow" data-reveal>Search</div>
    <h2 data-reveal style="--d:.05s">Find anything. <em class="it">Say it</em> like you would.</h2>
    <p data-reveal style="--d:.1s">Bindle asks the Spotlight index your Mac already keeps, so results land as you type, across every disk. It reads kinds, dates, sizes and places out of plain English.</p>
    <ul class="checks" data-reveal style="--d:.15s">
      <li><span><strong>Chips show what it understood.</strong> Click × to drop one.</span></li>
      <li><span><strong>This folder or everywhere</strong>, names or what’s inside the files.</span></li>
      <li><span><strong>Type <code>/</code> or <code>~</code></strong> to jump straight to a path.</span></li>
    </ul>
    <p style="margin-top:26px" data-reveal><a href="docs/search.html">Everything search understands →</a></p>
  </div>
  <div class="palette" data-on="search" data-reveal style="--d:.1s" aria-label="A search demo: queries typed in plain English and the chips Bindle makes from them">
    <div class="field">{SEARCH}<span class="typed">pdfs from last week over 5 mb in downloads</span><span class="caret" aria-hidden="true"></span></div>
    <div class="chips"></div>
    <div class="results"></div>
    <div class="foot"><span><kbd>↩</kbd> Open</span><span><kbd>⌘↩</kbd> Show in folder</span><span><kbd>⌘Y</kbd> Preview</span><span><kbd>esc</kbd> Back to your app</span></div>
  </div>
</div></section>

<section id="features"><div class="wrap">
  <div class="head">
    <div class="eyebrow" data-reveal>Why Bindle</div>
    <h2 data-reveal style="--d:.05s">Twelve things Bindle <em class="it">gets right.</em></h2>
    <p data-reveal style="--d:.1s">Everything you’d want to know sits right under the name. Folders are objects with their own colour. Nothing to configure.</p>
  </div>
  <div class="features">{fcards}</div>
</div></section>

<section id="drag"><div class="wrap split">
  <div class="copy">
    <div class="eyebrow" data-reveal>Drag, drop, share</div>
    <h2 data-reveal style="--d:.05s">Grab them all. <em class="it">Drop them anywhere.</em></h2>
    <p data-reveal style="--d:.1s">Files move the way your hands expect. Select a few, drag one, and the whole selection comes along, into a folder, another app, or straight onto the Trash.</p>
    <ul class="checks" data-reveal style="--d:.15s">
      <li><span><strong>The Dock’s Trash takes them</strong>, and so does the Trash in the sidebar, which lights up while you hover. Undo brings them back.</span></li>
      <li><span><strong>Share › AirDrop</strong> from the right-click menu or the toolbar. Mail, Messages and Notes are there too.</span></li>
      <li><span><strong>Open With, Get Info, Duplicate, Make Alias, Compress.</strong> Finder’s everyday tools, right where you reach for them.</span></li>
    </ul>
  </div>
  <div class="dnd" data-on="dnd" data-reveal style="--d:.1s" role="img" aria-label="Three selected photos are dragged onto the Trash in the sidebar, then brought back and shared with AirDrop">
    <div class="dnd-side" aria-hidden="true">
      <div class="srow"><span class="si">⌂</span>Home</div>
      <div class="srow"><span class="si">✦</span>Clean Up</div>
      <div class="srow trash"><span class="si"><svg viewBox="0 0 16 16" width="14" height="14"><path d="M3 4.5h10M6.5 4.5V3h3v1.5M4.5 4.5l.7 8.5h5.6l.7-8.5" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"/></svg></span>Trash</div>
      <div class="sh">Places</div>
      <div class="srow"><span class="dot" style="--h:205"></span>Desktop</div>
      <div class="srow"><span class="dot" style="--h:28"></span>Documents</div>
      <div class="srow on"><span class="dot" style="--h:175"></span>Lisbon trip</div>
    </div>
    <div class="dnd-main" aria-hidden="true">
      <div class="dnd-head"><b>Lisbon trip</b><span>5 files, 3 selected</span></div>
      <div class="rows"><div class="frow"><span class="fi" style="--h:8"></span><span><b>Itinerary.pdf</b><small>PDF document</small></span></div><div class="frow sel"><span class="fi" style="--h:200"></span><span><b>Tram 28.jpg</b><small>JPEG image</small></span></div><div class="frow sel"><span class="fi" style="--h:30"></span><span><b>Alfama.jpg</b><small>JPEG image</small></span></div><div class="frow sel"><span class="fi" style="--h:330"></span><span><b>Sunset.heic</b><small>HEIF image</small></span></div><div class="frow"><span class="fi" style="--h:140"></span><span><b>Budget.numbers</b><small>Numbers spreadsheet</small></span></div></div>
      <div class="dnd-stack"><i></i><i></i><i></i><b>3</b></div>
      <div class="dnd-menu">
        <div class="mi">Open</div><div class="mi">Open With<span>›</span></div><div class="sep"></div>
        <div class="mi">Get Info</div><div class="mi">Duplicate</div><div class="mi">Compress 3 Items</div>
        <div class="mi share">Share…<span>›</span>
          <div class="dnd-sub"><div class="mi air">AirDrop</div><div class="mi">Mail</div><div class="mi">Messages</div><div class="mi">Notes</div></div>
        </div>
      </div>
      <div class="dnd-toast"><span class="msg">Moved 3 items to Trash</span><span class="undo">Undo</span></div>
    </div>
  </div>
</div></section>

<section><div class="wrap split flip">
  <div class="copy">
    <div class="eyebrow" data-reveal>Folders</div>
    <h2 data-reveal style="--d:.05s">Read a folder <em class="it">at a glance.</em></h2>
    <p data-reveal style="--d:.1s">A big header says what’s inside and when it last changed. Every row carries its kind and size, so there’s no column to read across.</p>
    <ul class="checks" data-reveal style="--d:.15s">
      <li><span><strong>“6 files and 4 folders, updated just now.”</strong> Said like a person.</span></li>
      <li><span><strong>Rename right where the name is.</strong> <kbd>↩</kbd> keeps it, <kbd>esc</kbd> cancels.</span></li>
      <li><span><strong>Drop onto any folder</strong>, in the window or the sidebar. Its lid opens to take it.</span></li>
    </ul>
  </div>
  <div class="tilt-wrap" data-reveal><div class="window" data-tilt="14" data-from=".92">{pair("list", "The Studio folder as a list with sizes and kinds under every name")}</div></div>
</div></section>

<section id="clean-up"><div class="wrap split">
  <div class="copy">
    <div class="eyebrow" data-reveal>Clean Up</div>
    <h2 data-reveal style="--d:.05s">Space back, <em class="it">nothing lost.</em></h2>
    <p data-reveal style="--d:.1s">Press <kbd>⇧⌘K</kbd> and Bindle has a look around. Green cards are safe and come ticked. Orange ones are your call. Everything goes to the Trash, and Undo puts it back.</p>
    <p data-reveal style="--d:.15s;font-size:16px;color:var(--ink-3)">Go on, try it. Nothing here touches your files.</p>
  </div>
  <div class="clean" data-on="clean" data-reveal style="--d:.1s">
    <div class="clean-top"><div><h3>Clean Up</h3><div class="freed">Ticked and ready to go</div></div><div class="total"><b>0.0</b><small>GB</small></div></div>
    <div class="finds">{frows}</div>
    <div class="clean-go"><div class="undo-toast" role="status"><span>Moved to the Trash</span><button type="button">Undo</button></div><button class="btn primary go" type="button">Move to Trash</button></div>
  </div>
</div></section>

<section><div class="wrap">
  <div class="head">
    <div class="eyebrow" data-reveal>Paper</div>
    <h2 data-reveal style="--d:.05s">Paper by day. <em class="it">Espresso</em> by night.</h2>
    <p data-reveal style="--d:.1s">A sheet of paper floating in a glass frame, Liquid Glass on macOS 26, and a terracotta accent that turns amber after dark. Want your desktop to show through? <strong>View › Translucent Background</strong>. Drag the line.</p>
  </div>
  <div class="compare" data-on="compare" data-reveal>
    <img src="assets/list-light.png" width="1200" height="812" alt="Bindle in light mode" loading="lazy">
    <div class="night"><img src="assets/list-dark.png" width="1200" height="812" alt="Bindle in dark mode" loading="lazy"></div>
    <span class="lbl d">Day</span><span class="lbl n">Night</span>
    <div class="handle"><button class="knob" type="button" aria-label="Drag to compare day and night">{ARROWS}</button></div>
  </div>
</div></section>

<section id="keys"><div class="wrap">
  <div class="head">
    <div class="eyebrow" data-reveal>Keyboard</div>
    <h2 data-reveal style="--d:.05s">One shortcut, <em class="it">from anywhere.</em></h2>
    <p data-reveal style="--d:.1s">Press it in any app and Bindle comes forward with search open. Press esc and it hands you back.</p>
  </div>
  <div class="keys" data-on="keys" aria-label="Control, Shift, Space"><div class="key">⌃</div><div class="key">⇧</div><div class="key wide">space</div></div>
  <div class="shortcuts" data-reveal>{srows}</div>
  <p class="more" data-reveal><a href="docs/shortcuts.html">All the shortcuts →</a></p>
</div></section>

<section id="replace-finder"><div class="wrap split flip">
  <div class="copy">
    <div class="eyebrow" data-reveal>Replace Finder</div>
    <h2 data-reveal style="--d:.05s">One switch, and <em class="it">folders come here.</em></h2>
    <p data-reveal style="--d:.1s">Turn on <strong>Bindle › Replace Finder</strong>. Folders opened from Terminal, Spotlight or any app, and every “Show in Finder”, open in Bindle. Finder rests while Bindle runs.</p>
    <ul class="checks" data-reveal style="--d:.15s">
      <li><span><strong>“Show in Finder” shows it here</strong>, with the file already selected.</span></li>
      <li><span><strong>Finder stays out of the way.</strong> No windows, no dot in the Dock. It comes back when you quit Bindle.</span></li>
      <li><span><strong>Turn it off and everything goes back</strong>, just as it was.</span></li>
    </ul>
    <p class="fine" data-reveal style="--d:.2s">macOS keeps Finder’s icon in the Dock and lets Finder draw the Desktop, so Desktop icons rest too while Bindle runs. Dragging files onto the Dock’s Trash works as always.</p>
  </div>
  <div class="route" data-reveal style="--d:.1s">
    <div class="route-top">
      <div><h3>Replace Finder</h3><div class="sub">Where your folders open</div></div>
      <button class="switch" type="button" role="switch" aria-checked="true" aria-label="Replace Finder"><span></span></button>
    </div>
    <div class="routes">{rrows}</div>
    <div class="dock" aria-label="The Dock: Finder's icon stays, but only Bindle is running">
      <div class="tile finder"><div class="face" aria-hidden="true"></div><i></i><span>Finder</span></div>
      <div class="tile bindle"><img src="assets/icon.png" width="56" height="56" alt=""><i></i><span>Bindle</span></div>
    </div>
  </div>
</div></section>

<section id="get"><div class="wrap">
  <div class="get">
    <div class="copy">
      <div class="eyebrow" data-reveal>Get Bindle</div>
      <h2 data-reveal style="--d:.05s">Install it in <em class="it">a minute.</em></h2>
      <p data-reveal style="--d:.1s">One small app for macOS 15 or later, native on Apple silicon and Intel. Nothing else to install.</p>
      <p class="src" data-reveal style="--d:.14s">Prefer to build it yourself? <a href="https://github.com/MarkockiAdam/Bindle">The source is on GitHub</a>; <code>./build.sh run</code> does the rest.</p>
    </div>
    <div class="steps" data-reveal style="--d:.1s">
      <div class="step"><div><strong>Download</strong><p>Use <a href="#top">Download for Mac</a> at the top. Bindle.zip lands in your Downloads.</p></div></div>
      <div class="step"><div><strong>Move it to Applications</strong><p>Open Bindle.zip, then drag Bindle into your Applications folder.</p></div></div>
      <div class="step"><div><strong>Open it</strong><p>Bindle is notarized by Apple, so it opens like any other app. macOS just checks once that you meant to open something you downloaded.</p></div></div>
      <div class="step"><div><strong>Make it yours</strong><p>Turn on <strong>Bindle › Open at Login</strong>, so <kbd>⌃⇧Space</kbd> works from any app, and <strong>Bindle › Replace Finder</strong> to make it the one that opens your folders.</p></div></div>
    </div>
  </div>
</div></section>

<div class="end" data-on="end">
  <div class="wrap">
    <h2 data-reveal>Open a Finder <em class="it">you like.</em></h2>
  </div>
  <div class="word-face">{FACE}</div>
  <p class="word" aria-hidden="true">Bindle</p>
</div>
'''
page("index.html", "Bindle — a simpler, faster Finder for macOS",
     "Bindle is a warm, native SwiftUI file browser for macOS: plain-English search across every disk, Clean Up, split view and workspaces.", index, "", True)

def tabs(cur):
    t = [("index.html", "Overview", "docs"), ("search.html", "Search", "search"), ("clean-up.html", "Clean Up", "cleanup"), ("shortcuts.html", "Shortcuts", "shortcuts")]
    return '<nav class="doc-tabs" aria-label="Docs">' + "".join(f'<a href="{h}"{" aria-current=\"page\"" if k == cur else ""}>{l}</a>' for h, l, k in t) + "</nav>"

def kbd(k):
    if "double-click" in k or k == "Type letters":
        return k.replace("↩", "<kbd>↩</kbd>").replace("⌘-double-click", "<kbd>⌘</kbd>-double-click")
    if k == "⇧⌘H D O L A I": return "<kbd>⇧⌘H</kbd> D O L A I"
    parts = re.split(r'( · | / | then | … )', k)
    return "".join(p if p in (" · ", " / ", " then ", " … ") else f"<kbd>{p}</kbd>" for p in parts)

rows = [
 ("Everywhere", [("⌃⇧Space", "From any app: bring Bindle forward with search open (esc hands you back)"), ("⌘K / ⌘F", "Search every disk; type <code>/</code> or <code>~</code> to jump to a path"), ("⇧⌘K", "Clean Up")]),
 ("In search", [("↩", "Open"), ("⌘↩", "Show in its folder"), ("⌘Y", "Preview")]),
 ("Moving around", [("⌘[ · ⌘] · ⌘↑", "Back, forward, enclosing folder"), ("⇧⌘H D O L A I", "Home, Desktop, Documents, Downloads, Applications, iCloud"), ("Type letters", "Jump to a name"), ("↩ / double-click", "Open"), ("Space", "Quick Look; the arrows step through files")]),
 ("Windows and views", [("⌘1 / ⌘2", "List / grid"), ("⌘I", "Info panel, with folder sizes"), ("⌘T", "New tab"), ("⌥⌘↓ / ⌘-double-click", "Open folder in a new tab"), ("⌘D", "Split view: two folders side by side"), ("Tab · F5 · F6", "In split view: switch pane, copy or move the selection to the other pane"), ("⌃⌘S", "Save this window’s tabs and panes as a workspace"), ("⌃1 … ⌃9", "Reopen a workspace"), ("⇧⌘.", "Show hidden files")]),
 ("Files", [("⇧⌘N", "New folder"), ("⌘R", "Rename, right where the name is (↩ keeps it, esc cancels)"), ("⌘⌫ then ⌘Z", "Trash, undo"), ("⌘C / ⌘V", "Copy / paste files"), ("⌥⌘C", "Copy path"), ("⌃⌘T", "Pin folder to the sidebar (or drag it there)"), ("⌥⌘T", "Open Terminal here")]),
]
tables = "".join(f'<h2>{h}</h2><div class="table"><table><tbody>' + "".join(f'<tr><td>{kbd(k)}</td><td>{v}</td></tr>' for k, v in r) + '</tbody></table></div>' for h, r in rows)

page("docs/shortcuts.html", "Keyboard shortcuts — Bindle", "Every keyboard shortcut in Bindle, the simpler Finder for macOS.", f'''
<div class="wrap doc">
  {tabs("shortcuts")}
  <h1>Keyboard <em class="it">shortcuts</em></h1>
  <p class="lede">Bindle works well with a mouse and even better without one. The menus show these too.</p>
  {tables}
  <div class="note">{FACE}<p><kbd>⌃⇧Space</kbd> needs Bindle running: turn on <strong>Bindle › Open at Login</strong>. Change the shortcut under <strong>Bindle › Search From Any App</strong> (<kbd>⇧⌘Space</kbd> is taken by Spotlight).</p></div>
</div>''', "docs")

page("docs/search.html", "Search — Bindle", "How Bindle's plain-English search works: every disk, instant, with chips for what it understood.", f'''
<div class="wrap doc">
  {tabs("search")}
  <h1>Search like <em class="it">you talk.</em></h1>
  <p class="lede">Press <kbd>⌘K</kbd> in Bindle, or <kbd>⌃⇧Space</kbd> from any app, and type what you’re looking for in plain English.</p>
  <h2>Every disk, instantly</h2>
  <p>Bindle asks the Spotlight index that macOS already keeps for every disk. There’s nothing to index and nothing running in the background, so results arrive as you type.</p>
  <h2>What it understands</h2>
  <p>Mix any of these in one sentence. Each part Bindle understood shows up as a chip under the field; click its × to drop it.</p>
  <div class="table"><table><thead><tr><th>Part</th><th>You can type</th></tr></thead><tbody>
    <tr><td>Kind</td><td><code>pdfs</code> <code>photos</code> <code>screenshots</code> <code>videos</code> <code>songs</code> <code>apps</code> <code>folders</code> <code>spreadsheets</code> <code>presentations</code> <code>archives</code>, or an extension like <code>xlsx</code></td></tr>
    <tr><td>When</td><td><code>today</code> <code>yesterday</code> <code>recent</code> <code>this week</code> <code>last month</code> <code>last 3 days</code> <code>since march</code> <code>in 2024</code> <code>before june</code> <code>older than 6 months</code></td></tr>
    <tr><td>Size</td><td><code>big</code> (over 100 MB), <code>over 5 mb</code>, <code>bigger than 1 gb</code>, <code>smaller than 200 kb</code></td></tr>
    <tr><td>Where</td><td><code>in downloads</code> <code>in my documents folder</code> <code>on the t9 drive</code></td></tr>
    <tr><td>Words</td><td>Anything else is matched against names: <code>invoice</code>, <code>lisbon</code></td></tr>
  </tbody></table></div>
  <div class="chips"><span class="chip"><i>›</i>pdfs from last week over 5 mb in downloads</span><span class="chip"><i>›</i>big videos</span><span class="chip"><i>›</i>invoice xlsx since march</span></div>
  <h2>Filters and scope</h2>
  <p>The row under the field narrows to Folders, Images, PDFs, Video, Audio or Apps. <strong>This folder</strong> keeps the search inside the folder you’re in, and <strong>Contents</strong> looks inside files as well as at their names.</p>
  <h2>Jump to a path</h2>
  <p>Start with <code>/</code> or <code>~</code> to type a path, like <code>~/Documents/Taxes</code>, and press <kbd>↩</kbd> to go there.</p>
  <h2>With a result selected</h2>
  <div class="table"><table><tbody>
    <tr><td><kbd>↩</kbd></td><td>Open it</td></tr>
    <tr><td><kbd>⌘↩</kbd></td><td>Show it in its folder</td></tr>
    <tr><td><kbd>⌘Y</kbd></td><td>Preview it</td></tr>
    <tr><td><kbd>esc</kbd></td><td>Close search, and go back to the app you came from</td></tr>
  </tbody></table></div>
</div>''', "docs")

page("docs/clean-up.html", "Clean Up — Bindle", "How Bindle's Clean Up finds duplicates, old installers, screenshots and stale downloads, and how it keeps everything recoverable.", f'''
<div class="wrap doc">
  {tabs("cleanup")}
  <h1>Clean <em class="it">Up</em></h1>
  <p class="lede">Press <kbd>⇧⌘K</kbd>, or click Clean Up in the sidebar. Bindle has a look around and shows what it found as cards you can act on.</p>
  <h2>What it looks for</h2>
  <div class="table"><table><tbody>
    <tr><td>Duplicates</td><td>Byte-for-byte identical files (100 KB and up), not just files with the same name. The first copy in each set is kept. <span class="who safe" style="font-size:12px;font-weight:700;padding:2px 8px;border-radius:99px">Safe</span></td></tr>
    <tr><td>Installers</td><td>Disk images and installer packages in Downloads (<code>.dmg</code>, <code>.pkg</code>, <code>.iso</code>). Once the app is installed they aren’t needed. <span class="who safe" style="font-size:12px;font-weight:700;padding:2px 8px;border-radius:99px">Safe</span></td></tr>
    <tr><td>Old screenshots</td><td>Screenshots on your Desktop or in Downloads that are more than a month old. <span class="who call" style="font-size:12px;font-weight:700;padding:2px 8px;border-radius:99px">Your call</span></td></tr>
    <tr><td>Old downloads</td><td>Files that have sat in Downloads for over three months. <span class="who call" style="font-size:12px;font-weight:700;padding:2px 8px;border-radius:99px">Your call</span></td></tr>
    <tr><td>Large, untouched files</td><td>Files over 500 MB that haven’t changed in six months. <span class="who call" style="font-size:12px;font-weight:700;padding:2px 8px;border-radius:99px">Your call</span></td></tr>
  </tbody></table></div>
  <h2>Safe and your call</h2>
  <p><strong>Green cards are safe</strong> and come with everything ticked. <strong>Orange cards are your call</strong> and start empty, so nothing on them goes unless you tick it. The last copy of a duplicate is never removed, even if it also shows up on another card.</p>
  <h2>Nothing is lost</h2>
  <div class="note">{FACE}<p>Clean Up moves files to the Trash, never deletes them outright. The toast that confirms it has an Undo, and <kbd>⌘Z</kbd> works too.</p></div>
</div>''', "docs")


# ---------- Docs overview ----------
toc = [("start", "Get started"), ("window", "The window"), ("home", "Home"), ("files", "Working with files"), ("copies", "Copies and moves"),
       ("split", "Split view and tabs"), ("workspaces", "Workspaces"), ("replace", "Replace Finder"), ("look", "Light and dark")]
toc_html = '<nav class="toc" aria-label="On this page"><span>On this page</span>' + "".join(f'<a href="#{i}">{l}</a>' for i, l in toc) + "</nav>"
guides = [("search.html", 205, "Search", "Plain English, filters, paths, every disk."),
          ("clean-up.html", 140, "Clean Up", "What it finds, what’s safe, how Undo works."),
          ("shortcuts.html", 28, "Shortcuts", "Every key, in one place.")]
guide_cards = "".join(f'<a class="card guide" href="{h}">{folder(hue)}<h3>{t}</h3><p>{d}</p></a>' for h, hue, t, d in guides)

page("docs/index.html", "Docs — Bindle", "How to install and use Bindle, the simpler Finder for macOS: the window, Home, files, copies, split view, workspaces and appearance.", f'''
<div class="wrap doc doc-wide">
  {tabs("docs")}
  <h1>Bindle, from the start.</h1>
  <p class="lede">Everything Bindle does, one page at a time. New here? Start with <a href="#start">Get started</a>.</p>
  <div class="guides">{guide_cards}</div>
  <div class="doc-grid">
  {toc_html}
  <div class="doc-body">
  <h2 id="start">Get started</h2>
  <p>Download Bindle, open <strong>Bindle.zip</strong> and drag Bindle to Applications. It runs on macOS 15 or later. Prefer to build it yourself? <code>./build.sh run</code> in the source folder builds Bindle.app and opens it.</p>
  <p>Then turn on <strong>Bindle › Open at Login</strong>. Bindle has to be running for <kbd>⌃⇧Space</kbd> to work from other apps.</p>

  <h2 id="window">The window</h2>
  <p>Every window opens in the middle of your screen. The page sits like a sheet of paper inside one glass frame that the sidebar shares; on macOS 26 the search palette, toasts and copy progress are Liquid Glass. Turn on <strong>View › Translucent Background</strong> to let your desktop show softly through.</p>
  <p>The <strong>sidebar</strong> holds Home, Clean Up, the Trash, your Places (your home folder, Desktop, Documents, Downloads, Applications and iCloud Drive), anything you’ve pinned, and your disks with how full they are. Pin a folder with <kbd>⌃⌘T</kbd> or by dragging it onto the sidebar.</p>
  <p>Each folder opens with a big header that says what’s in it and when it changed, like “6 files and 4 folders, updated just now”. Switch between list and grid with <kbd>⌘1</kbd> and <kbd>⌘2</kbd>. The kind and size of every file sit under its name.</p>
  <p><kbd>⌘I</kbd> opens the info panel, which also works out folder sizes. <kbd>Space</kbd> opens Quick Look, and the arrow keys step through files while it’s open.</p>

  <h2 id="home">Home</h2>
  <p>New windows open on Home: a greeting, one search for everything, the files you had open lately, your main places, free space and Clean Up.</p>

  <h2 id="files">Working with files</h2>
  <ul>
    <li><strong>New folder:</strong> <kbd>⇧⌘N</kbd>. <strong>Rename:</strong> <kbd>⌘R</kbd>, right where the name is. <kbd>↩</kbd> keeps it, <kbd>esc</kbd> cancels.</li>
    <li><strong>Trash:</strong> <kbd>⌘⌫</kbd>, and <kbd>⌘Z</kbd> brings it back.</li>
    <li><strong>Copy and paste files</strong> with <kbd>⌘C</kbd> and <kbd>⌘V</kbd>. <kbd>⌥⌘C</kbd> copies the path instead.</li>
    <li><strong>Drag and drop:</strong> drag any selected file and the whole selection comes with it. Drop files into a window, or onto a folder in it or in the sidebar. The folder’s flap opens to take them. Dropping moves on the same disk and copies across disks; hold <kbd>⌥</kbd> to copy. A folder can’t be dropped into itself.</li>
    <li><strong>To the Trash by hand:</strong> drop files on the Dock’s Trash, or on <strong>Trash</strong> in the sidebar, which lights up while they hover. Both have Undo. Click Trash in the sidebar to see what’s in it.</li>
    <li><strong>Share:</strong> right-click › <strong>Share…</strong>, the Share button in the toolbar, or <strong>File › Share…</strong>. AirDrop, Mail, Messages, Notes and the rest of your Mac’s share options.</li>
    <li><strong>The right-click menu</strong> has <strong>Open With</strong> (your default app first), <strong>Get Info</strong>, <strong>Duplicate</strong>, <strong>Make Alias</strong> (<kbd>⌃⌘L</kbd>), <strong>Compress</strong> and <strong>Copy</strong>, like Finder’s.</li>
    <li><strong>Terminal here:</strong> <kbd>⌥⌘T</kbd>. <strong>Hidden files:</strong> <kbd>⇧⌘.</kbd></li>
  </ul>

  <h2 id="copies">Copies and moves</h2>
  <p>Big copies and moves show a progress bar with the time left and a Stop button. A stopped or failed copy leaves nothing half-written, and a move never deletes an original until all of it has arrived. Moves on the same disk are instant.</p>

  <h2 id="split">Split view and tabs</h2>
  <p><kbd>⌘D</kbd> shows two folders side by side. <kbd>Tab</kbd> switches pane, <kbd>F5</kbd> copies the selection to the other pane and <kbd>F6</kbd> moves it. <kbd>⌘T</kbd> opens a new tab; <kbd>⌥⌘↓</kbd> or <kbd>⌘</kbd>-double-click opens a folder in one.</p>

  <h2 id="workspaces">Workspaces</h2>
  <p><kbd>⌃⌘S</kbd> saves the window’s tabs and split panes as a workspace. Reopen one from the Workspaces menu, or with <kbd>⌃1</kbd> to <kbd>⌃9</kbd>.</p>

  <h2 id="replace">Replace Finder</h2>
  <p>Turn on <strong>Bindle › Replace Finder</strong>, or tick it on the last page of the welcome tour. Then:</p>
  <ul>
    <li><strong>Folders opened anywhere</strong> (Terminal’s <code>open .</code>, Spotlight, another app) open in a Bindle window, and Finder’s window closes. The first time, macOS asks whether Bindle may control Finder; Bindle needs that to see which folder Finder was asked to show.</li>
    <li><strong>“Show in Finder”</strong> in other apps opens the file’s folder in Bindle with the file selected. Apps that were already open pick this up when you next open them.</li>
    <li><strong>Finder rests</strong> while Bindle runs: no windows and no dot in the Dock. When you quit Bindle, Finder comes back.</li>
  </ul>
  <p>Some things stay with Finder, because macOS keeps them there: its icon in the Dock, the Desktop (its icons hide while Finder rests), and the Trash window. Turn the switch off and everything goes back to how it was.</p>

  <h2 id="look">Light and dark</h2>
  <p>Bindle follows your Mac by default. Pick Light or Dark with the moon in the bottom of the sidebar, or under <strong>View › Appearance</strong>. <strong>View › Translucent Background</strong> thins the window so your desktop shows through.</p>
  </div>
  </div>
</div>''', "docs")

# ---------- Q&A ----------
faq = [
 ("What is Bindle?", "A simpler, faster file browser for macOS, written in native SwiftUI with no dependencies. It opens on Home, searches every disk in plain English, and keeps the numbers you want right under each name."),
 ("Does it replace Finder?", "If you want it to. Turn on <strong>Bindle › Replace Finder</strong> and folders from every app, Terminal and Spotlight, and every “Show in Finder”, open in Bindle while Finder rests. Turn it off and Finder is back in charge. <a href=\"docs/index.html#replace\">How it works</a>."),
 ("Can I remove Finder from the Dock?", "No. macOS pins Finder’s icon to the Dock, and the only way around that is switching off System Integrity Protection, which we don’t recommend. With Replace Finder on, the icon stays but Finder isn’t running: there’s no dot under it."),
 ("Can I AirDrop files from Bindle?", "Yes. Right-click a file, or a whole selection, and choose <strong>Share… › AirDrop</strong>, or use the Share button in the toolbar. Mail, Messages and Notes are there too."),
 ("Can I drag files to the Trash?", "Yes: onto the Dock’s Trash, or onto <strong>Trash</strong> in Bindle’s sidebar, which lights up while you hover. Drag one selected file and the whole selection goes. Undo brings them back."),
 ("Which Macs does it run on?", "Any Mac on macOS 15 or later. Liquid Glass needs macOS 26; on macOS 15 those panels are plain paper."),
 ("What does it cost?", "Nothing. <a href=\"index.html#get\">Download it</a> and it’s yours, or build it from the source on GitHub."),
 ("Does Bindle build its own search index?", "No. It asks the Spotlight index that macOS already keeps for every disk, so there’s nothing to index and nothing running in the background. Results arrive as you type."),
 ("Search finds nothing on one of my disks. Why?", "Bindle can only find what Spotlight has indexed. If a disk is excluded from Spotlight, or still being indexed, its files won’t show up yet. Check <strong>System Settings › Spotlight</strong>."),
 ("Does Bindle send anything over the internet?", "No. There’s no account, no analytics and no network code in the app."),
 ("Can Clean Up delete something I need?", "It only ever moves files to the Trash, and the toast that confirms it has an Undo (so does <kbd>⌘Z</kbd>). Only the safe cards, exact duplicates and installers, come ticked; everything else waits for you. The last copy of a duplicate is never touched."),
 ("What happens if a copy stops halfway?", "Nothing is left half-written. A move never deletes an original until all of it has arrived at the new place."),
 ("How do I open Bindle from another app?", "Press <kbd>⌃⇧Space</kbd>. Bindle has to be running, so turn on <strong>Bindle › Open at Login</strong>. You can change the shortcut under <strong>Bindle › Search From Any App</strong>; <kbd>⇧⌘Space</kbd> is taken by Spotlight."),
 ("How do I switch between light and dark?", "Click the moon at the bottom of the sidebar, or choose <strong>View › Appearance</strong>. By default Bindle follows your Mac."),
 ("Where’s the full list of shortcuts?", "On the <a href=\"docs/shortcuts.html\">Shortcuts</a> page."),
]
faq_html = "".join(f'<details class="qa" data-reveal style="--d:{min(i,6)*0.04:.2f}s"><summary>{q}<span class="pm" aria-hidden="true"></span></summary><div class="a"><p>{a}</p></div></details>' for i, (q, a) in enumerate(faq))
page("faq.html", "Q&A — Bindle", "Answers to common questions about Bindle, the simpler Finder for macOS.", f'''
<div class="wrap doc">
  <div class="eyebrow">Q&amp;A</div>
  <h1>Questions, answered.</h1>
  <p class="lede">The things people ask first. Something missing? The <a href="docs/index.html">docs</a> go deeper.</p>
  <div class="faq">{faq_html}</div>
</div>''', "faq")

# ---------- Changelog ----------
release = [
 ("New", "Home: a greeting, one search for everything, the files you had open, your main places, free space and Clean Up."),
 ("New", "Plain-English search across every disk, built on Spotlight, with chips for what it understood."),
 ("New", "<kbd>⌃⇧Space</kbd> brings Bindle forward with search open from any app."),
 ("New", "Clean Up finds exact duplicates, old installers, screenshots, stale downloads and large untouched files."),
 ("New", "Split view with <kbd>F5</kbd> to copy and <kbd>F6</kbd> to move to the other pane."),
 ("New", "Workspaces save a window’s tabs and panes; reopen them with <kbd>⌃1</kbd> to <kbd>⌃9</kbd>."),
 ("New", "Copies and moves with progress, time left and Stop, and nothing left half-written."),
 ("New", "The Paper look: warm paper by day, espresso by night, a colour for every folder, and Bindle’s folder face."),
]
release05 = [
 ("New", "Drag several files at once: grab any selected file and the whole selection comes along, into folders, other apps or the Desktop."),
 ("New", "Drag files onto the Dock's Trash, or onto the new Trash in the sidebar, which lights up while you hover. Undo brings them back."),
 ("New", "Share, with AirDrop, Mail and Messages, from the right-click menu, the toolbar and the File menu."),
 ("New", "Finder's everyday actions: Open With, Get Info, Duplicate, Make Alias, Compress and Copy."),
]
rel05_html = "".join(f'<li><span class="badge">{k}</span><span>{v}</span></li>' for k, v in release05)
release04 = [
 ("New", "A new frame: the sidebar and the window's edge are one continuous glass surface, and the page floats inside it with an even margin, matching rounded corners and a soft shadow."),
 ("New", "Liquid Glass on macOS 26: the search palette, the Home search field, toasts and the copy progress card are frosted glass."),
 ("New", "Translucent Background, in the View menu, lets your desktop show softly through the window."),
 ("Improved", "Windows open in the centre of the screen, every time. More windows step down and to the right."),
 ("Improved", "Info opens beside the page, and the sidebar's list no longer slides under your name."),
]
rel04_html = "".join(f'<li><span class="badge">{k}</span><span>{v}</span></li>' for k, v in release04)
release031 = [
 ("Improved", "Calmer motion everywhere: Home, toasts, hovers, the folder lid and the welcome tour arrive softly and settle without bouncing. Everyday actions stay instant."),
]
rel031_html = "".join(f'<li><span class="badge">{k}</span><span>{v}</span></li>' for k, v in release031)
release03 = [
 ("New", "Replace Finder (Bindle menu, or the tour’s last page): folders opened from Terminal, Spotlight or any app, and “Show in Finder”, open in Bindle, and Finder rests while Bindle runs. Turn it off and everything goes back."),
 ("Fixed", "0.2’s Open Folders in Bindle didn’t take effect: macOS keeps folders with Finder. Replace Finder does the job instead."),
 ("Fixed", "Windows you close no longer come back the next time Bindle opens."),
 ("Fixed", "Folders sent from other apps no longer open an extra empty window."),
]
rel03_html = "".join(f'<li><span class="badge">{k}</span><span>{v}</span></li>' for k, v in release03)
release02 = [
 ("New", "A one-minute welcome tour: what Bindle does, the permissions it needs and why, the keys worth knowing, and how to make it your Finder. Replay it from Help."),
 ("New", "Open Folders in Bindle: folders opened from other apps, Terminal (<code>open .</code>) and Spotlight open in Bindle. Turn it off to hand them back to Finder."),
 ("Fixed", "New windows open with the full sidebar."),
]
rel02_html = "".join(f'<li><span class="badge">{k}</span><span>{v}</span></li>' for k, v in release02)
rel_html = "".join(f'<li><span class="badge">{k}</span><span>{v}</span></li>' for k, v in release)
page("changelog.html", "Changelog — Bindle", "What's new in Bindle, the simpler Finder for macOS.", f'''
<div class="wrap doc">
  <div class="eyebrow">Changelog</div>
  <h1>What’s new.</h1>
  <p class="lede">Every version of Bindle, newest first.</p>
  <div class="releases">
    <article class="release" data-reveal>
      <div class="rel-meta"><span class="ver">0.5</span><time datetime="2026-12">December 2026</time></div>
      <div class="rel-body"><h2>Drag, drop and share</h2><p>Files move the way your hands expect.</p><ul class="changes">{rel05_html}</ul></div>
    </article>
    <article class="release" data-reveal>
      <div class="rel-meta"><span class="ver">0.4</span><time datetime="2026-12">December 2026</time></div>
      <div class="rel-body"><h2>A new frame, and glass</h2><p>The window, rebuilt around a floating page.</p><ul class="changes">{rel04_html}</ul></div>
    </article>
    <article class="release" data-reveal>
      <div class="rel-meta"><span class="ver">0.3.1</span><time datetime="2026-12">December 2026</time></div>
      <div class="rel-body"><h2>Calmer motion</h2><p>Everything moves a little more gently.</p><ul class="changes">{rel031_html}</ul></div>
    </article>
    <article class="release" data-reveal>
      <div class="rel-meta"><span class="ver">0.3</span><time datetime="2026-12">December 2026</time></div>
      <div class="rel-body"><h2>Replace Finder</h2><p>One switch, and Bindle is where your Mac opens folders.</p><ul class="changes">{rel03_html}</ul></div>
    </article>
    <article class="release" data-reveal>
      <div class="rel-meta"><span class="ver">0.2</span><time datetime="2026-12">December 2026</time></div>
      <div class="rel-body"><h2>Welcome, and folders from anywhere</h2><p>Bindle now shows you around, and can open every folder your Mac opens.</p><ul class="changes">{rel02_html}</ul></div>
    </article>
    <article class="release" data-reveal>
      <div class="rel-meta"><span class="ver">0.1</span><time datetime="2026-12">December 2026</time></div>
      <div class="rel-body"><h2>The first version</h2><p>Bindle’s first build: a Finder you want to open.</p><ul class="changes">{rel_html}</ul></div>
    </article>
  </div>
</div>''', "changelog")
print("ok")
