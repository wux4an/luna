// luna doc's site (docs/specs/luna-doc.md): the theme switch (remembered),
// the phone's menu and the "copy" buttons. The pages work without it.
(function () {
  "use strict";
  var root = document.documentElement;
  function stored() {
    try { return localStorage.getItem("luna-doc-theme"); } catch (e) { return null; }
  }
  function store(value) {
    try { localStorage.setItem("luna-doc-theme", value); } catch (e) { /* private mode */ }
  }
  var theme = stored();
  if (theme === "light" || theme === "dark") root.setAttribute("data-theme", theme);

  function current() {
    var set = root.getAttribute("data-theme");
    if (set) return set;
    return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }

  document.addEventListener("DOMContentLoaded", function () {
    var button = document.getElementById("theme");
    if (button) {
      var label = function () {
        button.setAttribute("aria-label", button.getAttribute(current() === "dark" ? "data-to-light" : "data-to-dark"));
      };
      label();
      button.addEventListener("click", function () {
        var next = current() === "dark" ? "light" : "dark";
        root.setAttribute("data-theme", next);
        store(next);
        label();
      });
    }
    var menu = document.getElementById("menu");
    var side = document.getElementById("side");
    if (menu && side) {
      menu.addEventListener("click", function () {
        var open = side.classList.toggle("open");
        menu.setAttribute("aria-expanded", open ? "true" : "false");
      });
    }
    Array.prototype.forEach.call(document.querySelectorAll("[data-copy]"), function (el) {
      el.addEventListener("click", function () {
        var text = el.getAttribute("data-copy");
        if (text.charAt(0) === "#") text = location.href.replace(/#.*$/, "") + text;
        if (navigator.clipboard) navigator.clipboard.writeText(text);
      });
    });
  });
})();
