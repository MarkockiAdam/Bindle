// Light or dark: follows the system until you press the moon, like One itself.
(function () {
  var root = document.documentElement, key = "one-theme";
  root.classList.add("js");
  function saved() { try { return localStorage.getItem(key); } catch (e) { return null; } }
  function dark() { var t = root.dataset.theme; return t ? t === "dark" : matchMedia("(prefers-color-scheme: dark)").matches; }
  function sync() {
    if (dark()) root.setAttribute("data-dark", ""); else root.removeAttribute("data-dark");
    var b = document.querySelector(".theme");
    if (b) b.setAttribute("aria-label", dark() ? "Switch to light mode" : "Switch to dark mode");
  }
  var s = saved(); if (s === "light" || s === "dark") root.dataset.theme = s;
  sync();
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", sync);
  document.addEventListener("DOMContentLoaded", function () {
    sync();
    var b = document.querySelector(".theme");
    if (b) b.addEventListener("click", function () {
      root.dataset.theme = dark() ? "light" : "dark";
      try { localStorage.setItem(key, root.dataset.theme); } catch (e) {}
      sync();
    });
  });
})();
