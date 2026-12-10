// luna doc's site (internals/specs/luna-doc.md): the theme switch (remembered),
// the phone's menu, the "copy" buttons and the search. The pages work
// without it.
(function () {
  "use strict";
  var root = document.documentElement;
  function stored() {
    try { return localStorage.getItem("luna-doc-theme"); } catch (e) { return null; }
  }
  function store(value) {
    try { localStorage.setItem("luna-doc-theme", value); } catch (e) { /* private mode */ }
  }
  // The site's root: this script is <root>/_luna/site.js. A translated site
  // keeps its pages and its search index under <root>/<lang>/ (data-lang).
  var script = document.currentScript;
  var luna = script ? script.src.replace(/[^\/]*$/, "") : "_luna/";
  var siteRoot = luna.replace(/_luna\/$/, "");
  var lang = script && script.getAttribute("data-lang");
  // A deploy site (internals/specs/tour-deploy.md) has one index of names at its root and the guides of
  // each language in a file of their own; i18n.js says which language is the reader's.
  var deploy = root.hasAttribute("data-deploy");
  var version = script && script.src.indexOf("?") >= 0 ? script.src.replace(/^[^?]*/, "") : "";
  if (lang) {
    siteRoot += lang + "/";
    luna = siteRoot + "_luna/";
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
      document.addEventListener("luna-i18n", label);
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
    // The navigation keeps its scroll from page to page (this tab only);
    // without one kept, the current page's link is brought into view.
    if (side) {
      var kept = null;
      try { kept = sessionStorage.getItem("luna-doc-side"); } catch (e) { /* storage off */ }
      if (kept !== null) {
        side.scrollTop = parseInt(kept, 10) || 0;
      } else {
        var here = side.querySelector('[aria-current="page"]');
        // (By hand: scrollIntoView would also scroll the page.)
        if (here) side.scrollTop = here.getBoundingClientRect().top - side.getBoundingClientRect().top - side.clientHeight / 2;
      }
      var keep = function () {
        try { sessionStorage.setItem("luna-doc-side", String(side.scrollTop)); } catch (e) { /* storage off */ }
      };
      window.addEventListener("pagehide", keep);
      side.addEventListener("click", keep);
    }
    Array.prototype.forEach.call(document.querySelectorAll("[data-copy]"), function (el) {
      el.addEventListener("click", function () {
        var text = el.getAttribute("data-copy");
        if (text.charAt(0) === "#") text = location.href.replace(/#.*$/, "") + text;
        if (navigator.clipboard) navigator.clipboard.writeText(text);
      });
    });
    // "Copy as Markdown": the page's .md to the clipboard where it can be
    // read (a server), else opened (from the disk a page cannot read it).
    Array.prototype.forEach.call(document.querySelectorAll("[data-copy-md]"), function (el) {
      el.addEventListener("click", function (e) {
        if (!window.fetch || !navigator.clipboard || location.protocol === "file:") return;
        e.preventDefault();
        fetch(el.href).then(function (r) { return r.text(); }).then(function (text) {
          return navigator.clipboard.writeText(text);
        }).catch(function () { location.href = el.href; });
      });
    });
    highlight();
    setupSearch();
  });

  // --- Search --------------------------------------------------------------
  // The index (search/index.js, and search/words-<hex of the letter>.js for a large
  // site) is loaded by <script> tags, so the search works from file://.
  // Its rules are site.search_rules (src/cmd/doc/site.lua).

  var loading = {};
  function load(path, done) {
    if (loading[path] === true) return done();
    if (loading[path]) return loading[path].push(done);
    loading[path] = [done];
    var tag = document.createElement("script");
    tag.src = luna + path + (deploy ? version : "");
    tag.onload = tag.onerror = function () {
      var waiting = loading[path];
      loading[path] = true;
      waiting.forEach(function (fn) { fn(); });
    };
    document.head.appendChild(tag);
  }
  function index() { return window.lunaSearch; }

  // A deploy site: the reader's language's guides, appended to the names' entries (and their words
  // kept apart, their entries counted from `base`).
  function withGuides(done) {
    if (!deploy || !index()) return done();
    var code = window.lunaLang || "en", data = index();
    load("search/guides-" + code + ".js", function () {
      var g = data.guides && Object.prototype.hasOwnProperty.call(data.guides, code) ? data.guides[code] : null;
      if (!data.base) data.base = data.entries.length, data.names = data.entries, data.nameTexts = data.texts;
      data.entries = g ? data.names.concat(g.entries) : data.names;
      data.gwords = g ? g.words : {};
      data.texts = g ? g.texts : data.nameTexts;
      done();
    });
  }

  // The word parts a query needs, then `done`.
  function withWords(words, done) {
    var data = index();
    var need = [];
    words.forEach(function (w) {
      var letter = w.charAt(0);
      if (data.parts.indexOf(letter) >= 0 && !data.words[letter] && need.indexOf(letter) < 0) need.push(letter);
    });
    var left = need.length;
    if (left === 0) return done();
    need.forEach(function (letter) {
      load("search/words-" + letter.codePointAt(0).toString(16) + ".js", function () { if (--left === 0) done(); });
    });
  }

  function lower(s) { return (s || "").toLowerCase(); }
  function words(s) { return lower(s).match(/[a-z0-9_\u00c0-\uffff]+/g) || []; }
  function segments(name) { return lower(name).replace(/^@/, "").split(/[.:]/); }

  // How a query's word matches a name: the best of the rules.
  function nameScore(q, entry, R) {
    var n = lower(entry.n), segs = segments(entry.n), last = segs[segs.length - 1];
    if (n === q || last === q) return R.exact;
    if (n.indexOf(q) === 0 || last.indexOf(q) === 0 || n.replace(/^@/, "").indexOf(q) === 0) return R.prefix;
    if (/[.:]/.test(q)) {
      var qs = q.replace(/^@/, "").split(/[.:]/), j = 0;
      for (var i = 0; i < segs.length && j < qs.length; i++) if (segs[i].indexOf(qs[j]) === 0) j++;
      if (j === qs.length) return R.segments;
    }
    if (n.indexOf(q) >= 0) return R.substring;
    return 0;
  }

  function textScore(q, id, entry, R) {
    var best = 0;
    (entry.w || []).forEach(function (w) {
      w = lower(w);
      if (w === q || w.indexOf(q) === 0) best = Math.max(best, R.keyword);
    });
    if (best) return best;
    if (words(entry.s).some(function (w) { return w.indexOf(q) === 0; })) return R.summary;
    var data = index(), guide = data.base !== undefined && id >= data.base;
    var part = (guide ? data.gwords : data.words)[q.charAt(0)] || {};
    var at = guide ? id - data.base : id;
    for (var word in part) {
      if ((word === q || (q.length >= 3 && word.indexOf(q) === 0)) && part[word].indexOf(at) >= 0) return R.text;
    }
    return 0;
  }

  // Whether `name`'s parent classes (and theirs) include `q`.
  function inherits(name, q) {
    var parents = index().parents, seen = {}, queue = [name];
    while (queue.length) {
      var cls = queue.shift();
      if (seen[cls]) continue;
      seen[cls] = true;
      for (var key in parents) {
        if (lower(key) !== cls) continue;
        for (var i = 0; i < parents[key].length; i++) {
          var parent = lower(parents[key][i]);
          if (parent === q) return true;
          queue.push(parent);
        }
      }
    }
    return false;
  }

  // A type of the query against a type of a signature: 1, near, or 0. A
  // nullable type, a member of a union, a short name or a parent is near.
  function typeScore(q, t, R) {
    q = lower(q).replace(/\?$/, "");
    var whole = lower(t), parts = whole.replace(/\?$/, "").split("|");
    var nullable = /\?$/.test(whole) || parts.indexOf("nil") >= 0;
    var plain = parts.filter(function (p) { return p !== "nil"; });
    for (var i = 0; i < plain.length; i++) {
      var p = plain[i].replace(/\?$/, ""), dot = p.lastIndexOf(".");
      if (p === q || (dot >= 0 && p.slice(dot + 1) === q)) return plain.length === 1 && !nullable ? 1 : R.near;
    }
    for (var j = 0; j < plain.length; j++) if (inherits(plain[j].replace(/\?$/, ""), q)) return R.near;
    return 0;
  }

  // Each type of `wanted` against a distinct type of `have`: the sum, or -1.
  function sideScore(wanted, have, R) {
    var used = [], total = 0;
    for (var i = 0; i < wanted.length; i++) {
      var best = 0, at = -1;
      for (var j = 0; j < have.length; j++) {
        if (used[j]) continue;
        var s = typeScore(wanted[i], have[j], R);
        if (s > best) best = s, at = j;
      }
      if (at < 0) return -1;
      used[at] = true;
      total += best;
    }
    return total;
  }

  function signatureScore(query, entry, R) {
    if (!entry.i && !entry.o) return 0;
    var ins = sideScore(query.ins, entry.i || [], R), outs = sideScore(query.outs, entry.o || [], R);
    if (ins < 0 || outs < 0) return 0;
    var count = query.ins.length + query.outs.length;
    var extra = (entry.i || []).length + (entry.o || []).length - count;
    return R.signature * (ins + outs) / count - R.extra_type * extra;
  }

  function parse(text) {
    var arrow = text.indexOf("->");
    if (arrow >= 0) {
      var side = function (s) { return s.split(/[\s,]+/).filter(function (x) { return x; }); };
      var query = { ins: side(text.slice(0, arrow)), outs: side(text.slice(arrow + 2)) };
      if (query.ins.length + query.outs.length > 0) return { signature: query };
    }
    return { terms: lower(text).split(/\s+/).filter(function (x) { return x; }) };
  }

  // The results of `text`: [{entry, score}], best first, deprecated last.
  function search(text) {
    var data = index(), R = data.rules, query = parse(text), out = [];
    data.entries.forEach(function (entry, id) {
      var score = 0;
      if (query.signature) {
        score = signatureScore(query.signature, entry, R);
      } else {
        if (query.terms.length === 0) return;
        for (var i = 0; i < query.terms.length; i++) {
          var q = query.terms[i];
          var s = Math.max(nameScore(q, entry, R), textScore(q, id, entry, R));
          if (s === 0) return;
          score += s;
        }
      }
      if (score <= 0) return;
      if (entry.k === "module" || entry.k === "class" || entry.k === "alias" || entry.k === "enum") score += R.module;
      score -= R.length * entry.n.length / 100;
      out.push({ entry: entry, score: score });
    });
    out.sort(function (a, b) {
      if (!a.entry.d !== !b.entry.d) return a.entry.d ? 1 : -1;
      return b.score - a.score || (a.entry.n < b.entry.n ? -1 : a.entry.n > b.entry.n ? 1 : 0);
    });
    return out;
  }

  function run(text, done) {
    load("search/index.js", function () {
      if (!index()) return done([]);
      var query = parse(text);
      // (the guides come last, and the search right after: a language switched meanwhile is the one searched)
      withWords(query.terms || [], function () {
        withGuides(function () { done(search(text)); });
      });
    });
  }

  // A result's link: its page, with the words to highlight there.
  function link(entry, text) {
    var href = entry.h, hash = "";
    var at = href.indexOf("#");
    if (at >= 0) hash = href.slice(at), href = href.slice(0, at);
    var terms = parse(text).terms;
    if (terms && terms.length) href += "?h=" + encodeURIComponent(terms.join(" "));
    return siteRoot + href + hash;
  }

  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
  }

  function resultItem(r, text) {
    var data = index(), a = el("a", "result" + (r.entry.d ? " deprecated" : ""));
    a.href = link(r.entry, text);
    var kinds = data.texts.kinds, kind = r.entry.k;
    a.appendChild(el("span", "kind", Object.prototype.hasOwnProperty.call(kinds, kind) ? kinds[kind] : kind));
    a.appendChild(el("code", "name", r.entry.n));
    if (r.entry.s) a.appendChild(el("span", "summary", r.entry.s));
    return a;
  }

  function setupSearch() {
    var input = document.getElementById("q");
    if (!input) return;
    var form = input.form, pop = el("div", "search-pop"), chosen = -1, items = [];
    pop.id = "search-pop";
    pop.setAttribute("role", "listbox");
    pop.hidden = true;
    form.appendChild(pop);
    input.setAttribute("aria-controls", "search-pop");
    input.setAttribute("aria-autocomplete", "list");

    function choose(i) {
      if (items[chosen]) items[chosen].removeAttribute("aria-selected");
      chosen = i;
      if (items[chosen]) {
        items[chosen].setAttribute("aria-selected", "true");
        items[chosen].scrollIntoView({ block: "nearest" });
      }
    }
    function show() {
      var text = input.value.trim();
      if (!text) { pop.hidden = true; return; }
      run(text, function (results) {
        if (input.value.trim() !== text) return;
        pop.textContent = "";
        items = [];
        chosen = -1;
        if (results.length === 0) pop.appendChild(el("p", "none", index() ? index().texts.none : ""));
        results.slice(0, 8).forEach(function (r) {
          var item = resultItem(r, text);
          item.setAttribute("role", "option");
          items.push(item);
          pop.appendChild(item);
        });
        pop.hidden = false;
      });
    }
    input.addEventListener("input", show);
    input.addEventListener("focus", function () { load("search/index.js", function () {}); if (input.value) show(); });
    input.addEventListener("keydown", function (e) {
      if (e.key === "ArrowDown") { e.preventDefault(); choose(Math.min(chosen + 1, items.length - 1)); }
      else if (e.key === "ArrowUp") { e.preventDefault(); choose(Math.max(chosen - 1, 0)); }
      else if (e.key === "Enter" && items[chosen]) { e.preventDefault(); location.href = items[chosen].href; }
      else if (e.key === "Escape") { pop.hidden = true; input.blur(); }
    });
    document.addEventListener("click", function (e) { if (!form.contains(e.target)) pop.hidden = true; });
    document.addEventListener("keydown", function (e) {
      var t = e.target, typing = t && (t.tagName === "INPUT" || t.tagName === "TEXTAREA" || t.isContentEditable);
      if (e.key === "/" && !typing && !e.ctrlKey && !e.metaKey && !e.altKey) { e.preventDefault(); input.focus(); input.select(); }
    });

    // The search page: every result of ?q=.
    var page = document.getElementById("results");
    var q = new URLSearchParams(location.search).get("q");
    function results_page() {
      run(q, function (results) {
        page.textContent = "";
        if (results.length === 0) page.appendChild(el("p", "none", index() ? index().texts.none : ""));
        var list = el("ol", "results");
        results.slice(0, index() ? index().rules.limit : 50).forEach(function (r) {
          var li = el("li");
          li.appendChild(resultItem(r, q));
          list.appendChild(li);
        });
        page.appendChild(list);
      });
    }
    if (page && q) {
      input.value = q;
      results_page();
    }
    // A language switched on the page: what is shown is searched again, with the new language's guides.
    document.addEventListener("luna-i18n", function () {
      if (page && q) results_page();
      if (!pop.hidden && input.value.trim()) show();
    });
  }

  // For the console: lunaDoc.search("string -> integer", console.log).
  window.lunaDoc = { search: run };

  // The page a result opened: the words searched (?h=) marked in its text.
  function highlight() {
    var h = new URLSearchParams(location.search).get("h");
    var main = document.getElementById("content");
    if (!h || !main) return;
    var terms = h.toLowerCase().split(/\s+/).filter(function (x) { return x.length >= 2; });
    if (!terms.length) return;
    var pattern = new RegExp("(" + terms.map(function (t) { return t.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"); }).join("|") + ")", "gi");
    var walker = document.createTreeWalker(main, NodeFilter.SHOW_TEXT), nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    nodes.forEach(function (node) {
      if (!pattern.test(node.nodeValue)) return;
      pattern.lastIndex = 0;
      var frag = document.createDocumentFragment(), text = node.nodeValue, last = 0, m;
      while ((m = pattern.exec(text))) {
        frag.appendChild(document.createTextNode(text.slice(last, m.index)));
        frag.appendChild(el("mark", "hl", m[0]));
        last = m.index + m[0].length;
      }
      frag.appendChild(document.createTextNode(text.slice(last)));
      node.parentNode.replaceChild(frag, node);
    });
  }
})();
