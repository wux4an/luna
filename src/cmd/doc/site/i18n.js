// luna doc's deploy profile (internals/specs/tour-deploy.md): the interface's language of a site whose
// reference is written once, in English. The pages are complete without this script; with it, the
// texts that carry `data-i18n` (and `data-i18n-attr`) are replaced by the reader's catalog
// (_luna/i18n/<lang>.js), and the links to the guides go to their translations.
// The language is the switcher's choice (kept in localStorage), else navigator.languages, else English.
(function () {
  "use strict";
  var root = document.documentElement;
  var script = document.currentScript;
  var luna = script ? script.src.replace(/[^\/?#]*([?#].*)?$/, "") : "_luna/";
  var version = script && script.src.indexOf("?") >= 0 ? script.src.replace(/^[^?]*/, "") : "";
  var KEY = "luna-doc-lang";
  // What a catalog (or a table of names) holds of its own: never what every object inherits (`constructor`).
  function has(table, key) {
    return table != null && Object.prototype.hasOwnProperty.call(table, key);
  }
  function own(table, key) {
    return has(table, key) ? table[key] : null;
  }
  // A translated page is in its language, whatever the reader prefers.
  var pageLang = root.getAttribute("lang") || "en";
  var translated = pageLang !== "en";

  function stored() {
    try { return localStorage.getItem(KEY); } catch (e) { return null; }
  }
  function store(code) {
    try { localStorage.setItem(KEY, code); } catch (e) { /* private mode */ }
  }
  function supported() {
    var out = [];
    Array.prototype.forEach.call(document.querySelectorAll(".langs [data-lang]"), function (a) {
      out.push(a.getAttribute("data-lang"));
    });
    return out;
  }
  // The reader's language: the choice made, else the browser's, else English.
  function preferred() {
    var have = supported(), choice = stored();
    if (choice && have.indexOf(choice) >= 0) return choice;
    var list = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language];
    for (var i = 0; i < list.length; i++) {
      var code = String(list[i] || "").toLowerCase().split("-")[0];
      if (have.indexOf(code) >= 0) return code;
    }
    return "en";
  }

  // The switcher's list is in the page, below this script (it runs in the head): the reader's language
  // is known once the document is parsed.
  var current = translated ? pageLang : "en";
  // (site.js reads it for the search.)
  window.lunaLang = current;

  var loaded = Object.create(null);
  function catalog(code, done) {
    if (loaded[code]) return done(own(window.lunaI18n, code));
    var tag = document.createElement("script");
    tag.src = luna + "i18n/" + code + ".js" + version;
    tag.onload = function () { loaded[code] = true; done(own(window.lunaI18n, code)); };
    tag.onerror = function () { done(null); };
    document.head.appendChild(tag);
  }

  // A text with `{name}` placeholders: its parts, with the elements that carry the values (marked
  // data-i18n-arg, kept on the element the first time).
  function fill(el, text) {
    if (!el._args) {
      el._args = Object.create(null);
      Array.prototype.forEach.call(el.querySelectorAll("[data-i18n-arg]"), function (a) {
        el._args[a.getAttribute("data-i18n-arg")] = a;
      });
    }
    var args = el._args;
    if (Object.keys(args).length === 0) { el.textContent = text; return; }
    while (el.firstChild) el.removeChild(el.firstChild);
    text.split(/(\{\w+\})/).forEach(function (part) {
      var m = /^\{(\w+)\}$/.exec(part);
      if (m && args[m[1]]) el.appendChild(args[m[1]]);
      else if (part) el.appendChild(document.createTextNode(part));
    });
  }

  function texts(cat) {
    Array.prototype.forEach.call(document.querySelectorAll("[data-i18n]"), function (el) {
      var text = own(cat, el.getAttribute("data-i18n"));
      if (typeof text === "string") fill(el, text);
    });
    Array.prototype.forEach.call(document.querySelectorAll("[data-i18n-attr]"), function (el) {
      el.getAttribute("data-i18n-attr").split(/\s+/).forEach(function (pair) {
        var at = pair.indexOf("="), text = own(cat, pair.slice(at + 1));
        if (at > 0 && typeof text === "string") el.setAttribute(pair.slice(0, at), text);
      });
    });
  }

  // The links to a guide (or the home) go to its translation in `code`; English puts them back.
  var GUIDE = /^((?:\.\.\/)*)(guide\.[^\/?#]+\.html|index\.html)([?#].*)?$/;
  function links(code, cat) {
    Array.prototype.forEach.call(document.querySelectorAll("a[href]"), function (a) {
      if (a.hasAttribute("data-lang")) return;
      if (a._luna === undefined) a._luna = a.getAttribute("href");
      var m = GUIDE.exec(a._luna);
      if (!m) return;
      var there = code !== "en" && typeof own(cat, "g." + m[2]) === "string";
      a.setAttribute("href", there ? m[1] + code + "/" + m[2] + (m[3] || "") : a._luna);
      // The sidebar's titles are the guides' (the catalog has them).
      if (a.closest("#side")) {
        if (a._text === undefined) a._text = a.textContent;
        a.textContent = there ? own(cat, "g." + m[2]) : a._text;
      }
    });
  }

  function apply(code) {
    current = code;
    window.lunaLang = code;
    if (translated) return;
    catalog(code, function (cat) {
      if (!cat || current !== code) return;
      texts(cat);
      links(code, cat);
      // (The theme button's label follows the page's theme: site.js.)
      document.dispatchEvent(new Event("luna-i18n"));
    });
  }

  // The switcher of a reference page shows the language the interface is in.
  function mark(list, a) {
    Array.prototype.forEach.call(list.querySelectorAll("[data-lang]"), function (b) {
      if (b === a) b.setAttribute("aria-current", "true"); else b.removeAttribute("aria-current");
    });
    var summary = list.querySelector("summary");
    var label = summary && summary.lastChild;
    if (label && label.nodeType === 3) label.nodeValue = " " + a.textContent;
  }

  document.addEventListener("DOMContentLoaded", function () {
    // The switcher: a choice is kept; on a reference page it changes the language and stays, on
    // a guide it follows its link, to the translation.
    Array.prototype.forEach.call(document.querySelectorAll(".langs [data-lang]"), function (a) {
      a.addEventListener("click", function (e) {
        var code = a.getAttribute("data-lang");
        store(code);
        var list = a.closest(".langs");
        if (list && list.hasAttribute("data-stay") && window.fetch) {
          e.preventDefault();
          mark(list, a);
          list.removeAttribute("open");
          apply(code);
        }
      });
    });
    if (translated) return;
    var code = preferred();
    if (code === "en") return;
    var list = document.querySelector(".langs[data-stay]");
    var chosen = list && list.querySelector('[data-lang="' + code + '"]');
    if (chosen) mark(list, chosen);
    apply(code);
  });
})();
