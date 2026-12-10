// One's website: the tilt-to-focus window, reveals, the search demo, Clean Up, day/night and the keys.
// Everything still reads fine without it, and Reduce Motion gets the end states.
(function () {
  var root = document.documentElement;
  var still = matchMedia("(prefers-reduced-motion: reduce)").matches;
  var clamp = function (v) { return Math.max(0, Math.min(1, v)); };
  var ease = function (p) { return 1 - Math.pow(1 - p, 3); };

  requestAnimationFrame(function () { document.body.classList.add("ready"); });

  // ---- The bar tightens once you scroll.
  function bar() { root.classList.toggle("scrolled", scrollY > 24); }

  // ---- Windows lie back, then come to you as you scroll: rotateX to 0, scale to 1.
  var windows = [].slice.call(document.querySelectorAll("[data-tilt]"));
  var floats = [].slice.call(document.querySelectorAll("[data-float]"));
  // Each one chases where the scroll says it should be, a little each frame, so a wheel's notches
  // become one long glide instead of a jump per notch.
  var cur = new Map(), settling = false;
  function follow(el, target) {
    var c = cur.has(el) ? cur.get(el) : target;
    c += (target - c) * 0.09;
    if (Math.abs(target - c) < 0.0004) c = target; else settling = true;
    cur.set(el, c);
    return c;
  }
  function tilt() {
    var vh = innerHeight;
    settling = false;
    windows.forEach(function (el) {
      var r = el.parentElement.getBoundingClientRect();
      var p = follow(el, ease(clamp((vh * 0.98 - r.top) / (vh * 0.78))));
      var max = parseFloat(el.dataset.tilt) || 24, from = parseFloat(el.dataset.from) || 0.86;
      el.style.setProperty("--rx", (max * (1 - p)).toFixed(2) + "deg");
      el.style.setProperty("--s", (from + (1 - from) * p).toFixed(4));
      el.style.setProperty("--p", p.toFixed(3));
    });
    floats.forEach(function (el) {
      var r = el.parentElement.getBoundingClientRect();
      var p = follow(el, ease(clamp((vh * 0.98 - r.top) / (vh * 0.78))));
      var k = parseFloat(el.dataset.float) || 1;
      el.style.setProperty("--y", ((1 - p) * 90 * k - p * 30 * k).toFixed(1) + "px");
      el.style.setProperty("--o", clamp(p * 1.6 - 0.25).toFixed(3));
    });
  }
  var ticking = false;
  function onScroll() {
    if (ticking) return;
    ticking = true;
    requestAnimationFrame(function frame() {
      bar();
      if (!still) tilt();
      if (settling && !still) requestAnimationFrame(frame); else ticking = false;   // keep gliding until it lands
    });
  }
  addEventListener("scroll", onScroll, { passive: true });
  addEventListener("resize", onScroll);
  bar(); onScroll();

  // ---- Reveal on view, plus one-shot hooks for the demos.
  var io = new IntersectionObserver(function (entries) {
    entries.forEach(function (e) {
      if (!e.isIntersecting) return;
      e.target.classList.add("in");
      if (e.target.dataset.on && hooks[e.target.dataset.on]) hooks[e.target.dataset.on](e.target);
      io.unobserve(e.target);
    });
  }, { rootMargin: "0px 0px -12% 0px" });
  var hooks = {};
  document.querySelectorAll("[data-reveal], [data-on]").forEach(function (el) { io.observe(el); });

  var FACE = '<svg viewBox="0 0 40 34" aria-hidden="true" class="face"><path d="M2 6Q2 2 6 2H16L20 6H34Q38 6 38 10V28Q38 32 34 32H6Q2 32 2 28Z" fill="#F2B84B"/><ellipse class="eye" cx="14" cy="18" rx="2.2" ry="2.2" fill="#2B2420"/><ellipse class="eye" cx="26" cy="18" rx="2.2" ry="2.2" fill="#2B2420"/><path d="M16 23Q20 26 24 23" stroke="#2B2420" stroke-width="1.6" stroke-linecap="round" fill="none"/></svg>';

  // ---- Search: type a sentence, watch it turn into chips and results.
  hooks.search = function (box) {
    var typed = box.querySelector(".typed"), chips = box.querySelector(".chips"), list = box.querySelector(".results");
    var demos = [
      { q: "pdfs from last week over 5 mb in downloads", chips: [["PDFs", 8], ["Last 7 days", 205], ["Over 5 MB", 140], ["In Downloads", 285]],
        rows: [["pdf", "Lease agreement.pdf", "Downloads · 6.4 MB · Tuesday", "#C9503A"], ["pdf", "Tax return 2025.pdf", "Downloads · 12.1 MB · Monday", "#C9503A"], ["pdf", "Brand guidelines.pdf", "Downloads · 8.8 MB · Sunday", "#C9503A"], ["pdf", "Flight to Lisbon.pdf", "Downloads · 5.2 MB · Saturday", "#C9503A"]] },
      { q: "big videos", chips: [["Video", 285], ["Over 100 MB", 140]],
        rows: [["mov", "Wedding edit final.mov", "Movies · 4.1 GB", "#7A4FC9"], ["mp4", "Screen recording 2026-11-02.mp4", "Desktop · 812 MB", "#7A4FC9"], ["mov", "Drone over Sintra.mov", "T9 › Footage · 2.7 GB", "#7A4FC9"], ["mp4", "Keynote rehearsal.mp4", "Documents · 340 MB", "#7A4FC9"]] },
      { q: "invoice xlsx since march", chips: [[".xlsx", 140], ["Since March", 205]],
        rows: [["xls", "Invoice March.xlsx", "Studio › Invoices · 48 KB", "#2E8B57"], ["xls", "Invoice April.xlsx", "Studio › Invoices · 51 KB", "#2E8B57"], ["xls", "Invoice tracker.xlsx", "iCloud Drive · 120 KB", "#2E8B57"], ["xls", "Invoice template.xlsx", "Documents · 22 KB", "#2E8B57"]] }
    ];
    if (still) { show(demos[0], true); return; }
    var n = 0;
    function show(d, now) {
      chips.innerHTML = d.chips.map(function (c, i) { return '<span class="qchip" style="--h:' + c[1] + ';animation-delay:' + (i * 0.12) + 's">' + c[0] + "</span>"; }).join("");
      list.innerHTML = d.rows.map(function (r, i) {
        return '<div class="row" style="animation-delay:' + (0.25 + i * 0.09) + 's"><div class="doc-ic" data-x="' + r[0] + '" style="--c:' + r[3] + '"></div><div><b>' + r[1] + "</b><span>" + r[2] + "</span></div><kbd>↩</kbd></div>";
      }).join("");
      if (now) typed.textContent = d.q;
    }
    function run() {
      var d = demos[n++ % demos.length], i = 0;
      box.classList.add("leaving");   // the last answer drifts off first
      setTimeout(function () {
        chips.innerHTML = ""; list.innerHTML = ""; typed.textContent = "";
        box.classList.remove("leaving");
        (function type() {
          typed.textContent = d.q.slice(0, ++i);
          if (i < d.q.length) setTimeout(type, 52 + Math.random() * 22);   // an even hand, not a stutter
          else setTimeout(function () { show(d); setTimeout(run, 4200); }, 380);
        })();
      }, list.childElementCount ? 520 : 0);
    }
    run();
  };

  // ---- Clean Up: tick cards, watch the total, move to Trash, undo.
  (function () {
    var box = document.querySelector(".clean");
    if (!box) return;
    var total = box.querySelector(".total b"), go = box.querySelector(".go"), toast = box.querySelector(".undo-toast"), shown = 0, timer;
    var finds = [].slice.call(box.querySelectorAll(".find"));
    function sum() { return finds.reduce(function (s, f) { return s + (f.classList.contains("gone") || !f.querySelector("input").checked ? 0 : parseFloat(f.dataset.gb)); }, 0); }
    function count(to) {
      cancelAnimationFrame(timer);
      var from = shown, t0 = performance.now(), dur = still ? 0 : 1100;
      (function step(t) {
        var p = dur ? clamp((t - t0) / dur) : 1;
        shown = from + (to - from) * ease(p);
        total.textContent = shown.toFixed(1);
        if (p < 1) timer = requestAnimationFrame(step);
      })(t0);
    }
    function refresh() { var s = sum(); count(s); go.disabled = s === 0; go.style.opacity = s === 0 ? 0.5 : 1; }
    finds.forEach(function (f) { f.querySelector("input").addEventListener("change", refresh); });
    hooks.clean = function () { refresh(); };
    var trashed = [];
    go.addEventListener("click", function () {
      trashed = finds.filter(function (f) { return !f.classList.contains("gone") && f.querySelector("input").checked; });
      if (!trashed.length) return;
      var gb = trashed.reduce(function (s, f) { return s + parseFloat(f.dataset.gb); }, 0);
      trashed.forEach(function (f) { f.classList.add("gone"); f.querySelector("input").checked = false; f.querySelector("input").disabled = true; });
      toast.querySelector("span").textContent = "Moved " + gb.toFixed(1) + " GB to the Trash";
      toast.classList.add("on");
      refresh();
    });
    toast.querySelector("button").addEventListener("click", function () {
      trashed.forEach(function (f) { f.classList.remove("gone"); var i = f.querySelector("input"); i.disabled = false; i.checked = true; });
      toast.classList.remove("on");
      refresh();
    });
    toast.insertAdjacentHTML("afterbegin", FACE);
  })();

  // ---- Day and night: drag the line.
  document.querySelectorAll(".compare").forEach(function (c) {
    var knob = c.querySelector(".knob"), dragging = false;
    function set(x) { var r = c.getBoundingClientRect(); c.style.setProperty("--x", (clamp((x - r.left) / r.width) * 100).toFixed(2) + "%"); }
    c.addEventListener("pointerdown", function (e) { dragging = true; c.setPointerCapture(e.pointerId); set(e.clientX); });
    c.addEventListener("pointermove", function (e) { if (dragging) set(e.clientX); });
    c.addEventListener("pointerup", function () { dragging = false; });
    c.addEventListener("pointercancel", function () { dragging = false; });
    knob.addEventListener("keydown", function (e) {
      var v = parseFloat(getComputedStyle(c).getPropertyValue("--x")) || 50;
      if (e.key === "ArrowLeft" || e.key === "ArrowRight") { e.preventDefault(); c.style.setProperty("--x", Math.max(0, Math.min(100, v + (e.key === "ArrowLeft" ? -5 : 5))) + "%"); }
    });
  });
  hooks.compare = function (c) {
    if (still) return;
    var t0 = performance.now();
    (function sweep(t) { // a small hint that it moves: 50% → 30% → 50%
      var p = clamp((t - t0) / 2600), q = p * p * (3 - 2 * p), x = 50 - 18 * Math.sin(q * Math.PI);   // eased both ways
      c.style.setProperty("--x", x.toFixed(2) + "%");
      if (p < 1) requestAnimationFrame(sweep);
    })(t0);
  };

  // ---- ⌃⇧Space: press the keys in turn.
  hooks.keys = function (row) {
    var keys = [].slice.call(row.querySelectorAll(".key"));
    if (still) return;
    function press() {
      keys.forEach(function (k, i) { setTimeout(function () { k.classList.add("down"); }, i * 200); });
      setTimeout(function () { keys.forEach(function (k, i) { setTimeout(function () { k.classList.remove("down"); }, i * 90); }); }, 1500);
    }
    press(); setInterval(press, 4400);
  };

  // ---- The face peeks over the wordmark.
  hooks.end = function () {};

  // ---- Docs: light up the section you're reading.
  var toc = [].slice.call(document.querySelectorAll(".toc a"));
  var heads = toc.map(function (a) { return document.querySelector(a.getAttribute("href")); });
  function spy() {
    var on = 0;
    heads.forEach(function (h, i) { if (h && h.getBoundingClientRect().top < innerHeight * 0.3) on = i; });
    toc.forEach(function (a, i) { a.classList.toggle("on", i === on); });
  }
  if (toc.length) { addEventListener("scroll", spy, { passive: true }); spy(); }

  // ---- Drag, drop, share: the selection flies to the Trash, Undo brings it back, then Share › AirDrop.
  hooks.dnd = function (box) {
    var sel = box.querySelectorAll(".frow.sel"), trash = box.querySelector(".srow.trash"), main = box.querySelector(".dnd-main");
    var msg = box.querySelector(".dnd-toast .msg"), undo = box.querySelector(".dnd-toast .undo");
    var states = ["s-lift", "s-hot", "s-drop", "s-menu", "s-sub", "s-air", "s-sent"];
    function at(el, of) { var a = el.getBoundingClientRect(), b = of.getBoundingClientRect(); return { x: a.left - b.left, y: a.top - b.top, h: a.height }; }
    function stackTo(el, dx) { var r = at(el, main); box.style.setProperty("--x", (r.x + dx) + "px"); box.style.setProperty("--y", (r.y + r.h / 2 - 23) + "px"); }
    function on(c) { box.classList.add(c); }
    function off(list) { list.forEach(function (c) { box.classList.remove(c); }); }
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) {   // one still frame: the Share menu with AirDrop picked
      var r = at(sel[0], main); main.style.setProperty("--mx", (r.x + 34) + "px"); main.style.setProperty("--my", (r.y + 20) + "px");
      ["s-menu", "s-sub", "s-air"].forEach(on); return;
    }
    var steps = [
      [0, function () { off(states); msg.textContent = "Moved 3 items to Trash"; undo.hidden = false; stackTo(sel[1], 60); }],
      [700, function () { on("s-lift"); }],
      [1500, function () { stackTo(trash, 56); }],
      [2600, function () { on("s-hot"); }],
      [3300, function () { on("s-drop"); }],
      [4100, function () { box.classList.remove("s-hot"); }],
      [6200, function () { off(["s-lift", "s-drop"]); }],
      [7600, function () { var r = at(sel[1], main); main.style.setProperty("--mx", (r.x + 34) + "px"); main.style.setProperty("--my", (r.y + 18) + "px"); on("s-menu"); }],
      [8500, function () { on("s-sub"); }],
      [9300, function () { on("s-air"); }],
      [10100, function () { off(["s-menu", "s-sub", "s-air"]); msg.textContent = "Sent 3 photos with AirDrop"; undo.hidden = true; on("s-sent"); }],
      [12300, function () { off(["s-sent"]); }],
    ];
    function run() {
      steps.forEach(function (s) { setTimeout(s[1], s[0]); });
      setTimeout(run, 13600);
    }
    run();
  };

  // ---- Replace Finder: the switch sends the routes back to Finder and back.
  document.querySelectorAll(".route .switch").forEach(function (sw) {
    sw.addEventListener("click", function () {
      var off = sw.closest(".route").classList.toggle("off");
      sw.setAttribute("aria-checked", off ? "false" : "true");
    });
  });

  // ---- Copy buttons.
  // After a click the meta line hands over to "what next": the download itself is the browser's.
  var dl = document.getElementById("download"), next = document.querySelector(".dl-next");
  if (dl && next) dl.addEventListener("click", function () {
    next.hidden = false;
    requestAnimationFrame(function () { next.classList.add("on"); });
  });

  document.querySelectorAll(".copybtn").forEach(function (b) {
    b.addEventListener("click", function () {
      var text = b.parentElement.querySelector("code").textContent;
      (navigator.clipboard ? navigator.clipboard.writeText(text) : Promise.reject()).then(function () {
        b.textContent = "Copied"; setTimeout(function () { b.textContent = "Copy"; }, 1400);
      }, function () {});
    });
  });
})();
