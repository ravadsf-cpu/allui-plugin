#!/usr/bin/env node
/*
 * allui render check: opens a running page in a real browser and measures the
 * things that make a page look made by a machine, instead of trusting that the
 * code says the right words. Run it on the built, running app:
 *
 *   node check-page.mjs http://localhost:3000 --audience b2c --surface landing
 *
 * Every page is checked for: errors in the console, failed requests, sideways
 * scroll at 390px, body text under 16px on a phone, tap targets under 44px,
 * em dashes, leaked placeholders, dead links, generic button copy, broken
 * images and fonts, hand-drawn SVG standing in for real imagery, and text that
 * cannot be read against its ground (light and dark). A landing page is also
 * checked for the three things that make a page look designed rather than
 * typeset: a header with a wordmark and real links whose items do not overlap,
 * at both widths; an accent spent in several different jobs instead of once on
 * a button; and a picture drawn somewhere on it. A page for consumers is
 * also checked for: 300 words or fewer, a big visual on the first screen, a
 * hero that answers the pointer, a pinned scroll story whose frames differ, and
 * motion on nearly every screen. A cause page is checked like a b2b one.
 *
 * With --site it checks the whole site instead of one page, because a site can
 * pass on its landing page and be undesigned everywhere else:
 *
 *   node check-page.mjs http://localhost:3000 --site --max-routes 12
 *
 * It reads the header's and the footer's links, visits every same-origin route
 * they point at up to the cap, and runs the same gates on each one, reporting
 * per route. The gates that only mean something on a landing page (the hero
 * band, the display-size headline, the consumer layer) are off on a sub-page,
 * and the two gates that ask a page to be worth looking at are warnings rather
 * than failures on a route with no visual job (a privacy policy, a contact
 * page, a sign-in, the 404). Across the routes it also fails a missing or
 * different header, a type pair that changes, the accent disappearing, a
 * header or footer link that leads nowhere, and a framework default 404.
 * Without --site nothing changes: single-page mode behaves exactly as before.
 *
 * Exit 0 pass, 1 fail, 3 could not run. The first output line is the verdict.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readdirSync } from "node:fs";
import { createRequire } from "node:module";
import { homedir, tmpdir } from "node:os";
import path from "node:path";

const args = process.argv.slice(2);
const url = args.find((a) => /^https?:\/\//.test(a));
const flag = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] ? args[i + 1] : fallback;
};
const audience = flag("audience", "b2b");
const surface = flag("surface", "landing");
const out = flag("out", path.join(tmpdir(), "allui-check"));
/* Site mode: the same checks on every route the header and footer lead to, because a site can pass on
   its landing page and be undesigned everywhere else. Additive: without --site nothing below changes. */
const site = args.includes("--site");
const maxRoutes = Math.max(1, Math.min(24, parseInt(flag("max-routes", "12"), 10) || 12));
if (!url) {
  console.log("ALLUI RENDER CHECK: UNAVAILABLE\n  usage: node check-page.mjs <url> [--audience b2b|b2c|cause] [--surface landing|app] [--site] [--max-routes 12]");
  process.exit(3);
}

/* Playwright is found in the project, then in npx's cache; Chromium is the bundled one, then installed Chrome. */
function loadPlaywright() {
  const bases = [process.cwd()];
  const npx = path.join(homedir(), ".npm", "_npx");
  if (existsSync(npx)) for (const d of readdirSync(npx)) bases.push(path.join(npx, d));
  for (const base of bases) {
    for (const name of ["playwright", "playwright-core"]) {
      try {
        return createRequire(path.join(base, "noop.js"))(name);
      } catch {
        /* try the next one */
      }
    }
  }
  return null;
}
const pw = loadPlaywright();
const unavailable = (why) => {
  console.log(
    `ALLUI RENDER CHECK: UNAVAILABLE\n  ${why}\n  Install it in the project and run again: npm i -D playwright && npx playwright install chromium`,
  );
  process.exit(3);
};
if (!pw) unavailable("Playwright is not installed here.");
let browser;
try {
  browser = await pw.chromium.launch();
} catch {
  try {
    browser = await pw.chromium.launch({ channel: "chrome" });
  } catch {
    unavailable("No Chromium or Chrome could be started.");
  }
}

mkdirSync(out, { recursive: true });
let fails = [];
let warns = [];
let facts = [];
let shots = [];
const fail = (m) => fails.push(m);
const hash = (buf) => createHash("sha1").update(buf).digest("hex").slice(0, 8);
const list = (items, n = 4) => items.slice(0, n).join("; ") + (items.length > n ? `; and ${items.length - n} more` : "");

/* Runs inside the page. Reports what is wrong, never throws. */
const probe = (isPhone) => {
  const shown = (e) => {
    const r = e.getBoundingClientRect();
    const s = getComputedStyle(e);
    return r.width >= 4 && r.height >= 4 && s.visibility !== "hidden" && s.display !== "none" && parseFloat(s.opacity) > 0.05;
  };
  const label = (e) => (e.getAttribute("aria-label") || e.innerText || e.tagName).trim().replace(/\s+/g, " ").slice(0, 28);
  const res = {};
  const root = document.documentElement;
  res.overflow = root.scrollWidth - root.clientWidth;
  const main = document.querySelector("main") || document.body;
  const text = main.innerText || "";
  res.words = text.split(/\s+/).filter(Boolean).length;
  res.emDashes = (document.body.innerText.match(/\u2014/g) || []).length;
  res.placeholders = [...new Set(document.body.innerText.match(/lorem ipsum|\{\{[^}]*\}\}|\[object Object\]|\bundefined\b|\bNaN\b|Your Company|example\.com/gi) || [])];
  res.deadLinks = [...document.querySelectorAll('a[href="#"], a:not([href])')].filter((a) => !a.getAttribute("role") && shown(a)).map(label);
  res.genericButtons = [...document.querySelectorAll("a, button")].filter((e) => shown(e) && /^(get started( for free| free)?|learn more|sign up now|click here)$/i.test((e.innerText || "").trim())).map(label);
  res.brokenImages = [...document.images].filter((i) => i.complete && i.naturalWidth === 0 && shown(i)).map((i) => (i.currentSrc || i.src).slice(-40));
  /* An SVG written in the code and serialised into an image: a drawing standing in for the real thing.
     Only at a size that is doing a picture's job, so icons and hairline textures are left alone. */
  res.drawnImages = [...document.images]
    .filter((i) => {
      if (!shown(i) || !/^data:image\/svg\+xml/i.test(i.currentSrc || i.src)) return false;
      const r = i.getBoundingClientRect();
      return r.width * r.height > 15000;
    })
    .map((i) => `${label(i)} ${Math.round(i.getBoundingClientRect().width)}x${Math.round(i.getBoundingClientRect().height)}`);
  res.noAlt = [...document.images].filter((i) => shown(i) && !i.hasAttribute("alt")).length;
  res.fontErrors = [...document.fonts].filter((f) => f.status === "error").map((f) => f.family);
  /* Is there a page here at all, or only type and boxes? Measured on the axes that separated a flat
     document (every one of these zero) from real pages (four of five present). */
  const areaOf = (e) => { const r = e.getBoundingClientRect(); return r.width * r.height; };
  res.scene = document.querySelectorAll("canvas, video").length;
  res.bigMedia = [...document.querySelectorAll("img, picture, video, canvas, svg")].filter((e) => shown(e) && areaOf(e) > 40000).length;
  let biggestPaint = 0;
  for (const e of document.querySelectorAll("*")) {
    if (!shown(e)) continue;
    const bi = getComputedStyle(e).backgroundImage;
    if (bi && bi !== "none") biggestPaint = Math.max(biggestPaint, areaOf(e));
  }
  res.paintPct = Math.round((biggestPaint / (innerWidth * innerHeight)) * 100);
  /* Image and video FILES the page loads, which is the one measurement that separated the flat page
     from every good one (22 Dec 2026, at 1440x900 after scrolling: Econi 0, adi-sanghavi 5,
     forsemus.org 5, linear 8, supabase 12, resend 10, allui 4). An SVG data URI the page drew itself
     is not material, and nor is a favicon-sized sprite. */
  res.realMedia = [...document.querySelectorAll("img, video, picture source")].filter((e) => {
    const src = e.currentSrc || e.src || e.getAttribute("src") || "";
    if (!src || src.startsWith("data:image/svg")) return false;
    return areaOf(e.tagName === "SOURCE" ? e.parentElement : e) > 20000;
  }).length;
  for (const e of document.querySelectorAll("*")) {
    const bi = getComputedStyle(e).backgroundImage;
    if (bi && /url\(/.test(bi) && !/data:image\/svg/.test(bi) && areaOf(e) > 20000) res.realMedia++;
  }
  res.keyframes = (() => {
    let n = 0;
    for (const sheet of document.styleSheets) {
      try { for (const rule of sheet.cssRules) if (rule.type === CSSRule.KEYFRAMES_RULE) n++; } catch { /* cross-origin */ }
    }
    return n;
  })();
  res.anims = document.getAnimations().length;
  const h1 = document.querySelector("h1");
  res.h1 = h1 ? h1.innerText.trim().slice(0, 60) : null;
  res.h1Font = h1 ? getComputedStyle(h1).fontFamily.split(",")[0].replace(/["']/g, "") : null;
  /* The type pair, for comparing one route against another: a sub-page that quietly reverts to the
     system stack is the failure the site gate exists to catch, and it is invisible in the code. */
  res.bodyFont = getComputedStyle(document.body).fontFamily.split(",")[0].replace(/["']/g, "");
  if (isPhone) {
    res.smallBody = [...document.querySelectorAll("p, li, dd, blockquote, figcaption")]
      .filter((e) => shown(e) && (e.innerText || "").trim().length > 50 && e.querySelector("p, li") === null && parseFloat(getComputedStyle(e).fontSize) < 16)
      .map((e) => ({ text: `"${label(e)}" ${getComputedStyle(e).fontSize}`, size: parseFloat(getComputedStyle(e).fontSize) }));
    res.smallTargets = [...document.querySelectorAll('a[href], button, [role=button], [role=tab], [role=switch], input:not([type=hidden]), select, textarea, summary')]
      .filter((e) => {
        if (!shown(e)) return false;
        const r = e.getBoundingClientRect();
        if (r.right < 0 || r.left > innerWidth) return false;
        const inline = getComputedStyle(e).display === "inline" && e.closest("p, li, dd, figcaption, blockquote");
        return !inline && (r.height < 40 || r.width < 40);
      })
      .map((e) => `${label(e)} ${Math.round(e.getBoundingClientRect().width)}x${Math.round(e.getBoundingClientRect().height)}`);
  }
  /* Contrast: text against the solid colour behind it. Anything over an image, a gradient or a canvas is left alone. */
  const cv = document.createElement("canvas").getContext("2d", { willReadFrequently: true });
  const rgba = (c) => {
    cv.clearRect(0, 0, 1, 1);
    cv.fillStyle = "#000";
    cv.fillStyle = c;
    cv.fillRect(0, 0, 1, 1);
    const d = cv.getImageData(0, 0, 1, 1).data;
    return [d[0], d[1], d[2], d[3] / 255];
  };
  const lum = ([r, g, b]) => 0.2126 * ((r /= 255) <= 0.03928 ? r / 12.92 : ((r + 0.055) / 1.055) ** 2.4) + 0.7152 * ((g /= 255) <= 0.03928 ? g / 12.92 : ((g + 0.055) / 1.055) ** 2.4) + 0.0722 * ((b /= 255) <= 0.03928 ? b / 12.92 : ((b + 0.055) / 1.055) ** 2.4);
  const over = (top, under) => top.slice(0, 3).map((v, i) => v * top[3] + under[i] * (1 - top[3])).concat([1]);
  const ground = (el) => {
    let acc = null;
    const chain = [];
    for (let e = el; e; e = e.parentElement) chain.push(e);
    for (const e of chain) {
      const s = getComputedStyle(e);
      if (s.backgroundImage !== "none") return null;
      const c = rgba(s.backgroundColor);
      if (c[3] > 0) {
        acc = acc ? over(acc, c.slice(0, 3).concat([1])) : c;
        if (c[3] >= 0.99) break;
      }
    }
    const base = acc ? (acc[3] >= 0.99 ? acc : over(acc, [255, 255, 255])) : [255, 255, 255, 1];
    return base;
  };
  const low = [];
  const soft = [];
  for (const el of main.querySelectorAll("*")) {
    if (!shown(el)) continue;
    const own = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim().length > 2);
    if (!own) continue;
    const busy = el.closest("section, header, footer, main > div")?.querySelector("canvas, video");
    if (busy) continue;
    const bg = ground(el);
    if (!bg) continue;
    const s = getComputedStyle(el);
    const fg = rgba(s.color);
    const fgOn = over(fg, bg);
    const a = lum(fgOn) + 0.05;
    const b = lum(bg) + 0.05;
    const ratio = Math.max(a, b) / Math.min(a, b);
    const size = parseFloat(s.fontSize);
    const large = size >= 24 || (size >= 18.66 && parseInt(s.fontWeight, 10) >= 700);
    const item = `"${label(el)}" ${ratio.toFixed(1)}:1`;
    if (ratio < 3) low.push(item);
    else if (ratio < (large ? 3 : 4.5)) soft.push(item);
  }
  res.unreadable = low;
  res.faint = soft;
  return res;
};

/* The header, run at both widths. A landing page with no header reads as unfinished before anyone
   reads a word. The half of this that matters as much as existence is the overlap: the page this was
   written for carried nav pills sitting on top of each other in visible vertical steps, and a check
   that only asked "is there a nav" would have passed it. */
const headerProbe = () => {
  const shown = (e) => {
    const r = e.getBoundingClientRect();
    const s = getComputedStyle(e);
    return r.width >= 4 && r.height >= 4 && s.visibility !== "hidden" && s.display !== "none" && parseFloat(s.opacity) > 0.05;
  };
  const label = (e) => (e.getAttribute("aria-label") || e.innerText || e.tagName).trim().replace(/\s+/g, " ").slice(0, 28);
  const vw = innerWidth;
  /* A bar across the top of the page: not a sidebar, not a footer nav, not an in-page tab strip. */
  const bars = [...document.querySelectorAll("header, nav, [role=banner], [role=navigation]")].filter((e) => {
    if (!shown(e)) return false;
    const r = e.getBoundingClientRect();
    return r.top + scrollY <= 180 && r.width >= vw * 0.4;
  });
  const bar = bars
    .filter((e) => !bars.some((o) => o !== e && o.contains(e)))
    .sort((a, b) => b.getBoundingClientRect().width - a.getBoundingClientRect().width)[0];
  if (!bar) return { found: false };
  const barRect = bar.getBoundingClientRect();
  const all = [...bar.querySelectorAll("a[href], button, [role=button], [role=link]")].filter((e) => shown(e));
  /* Leaves only, so a link wrapped around a link is one item and not two overlapping ones. */
  const items = all.filter((e) => !all.some((o) => o !== e && e.contains(o)));
  const leftZone = barRect.left + barRect.width * 0.4;
  const marks = [...bar.querySelectorAll("img, svg")].filter((e) => shown(e));
  const wordmark =
    items.find((e) => {
      if (e.getBoundingClientRect().left > leftZone) return false;
      if (marks.some((m) => e.contains(m))) return true;
      const t = (e.innerText || "").trim();
      return t.length > 0 && t.length <= 24;
    }) ||
    marks.find((m) => m.getBoundingClientRect().left <= leftZone) ||
    null;
  const realHref = (e) => {
    const h = (e.getAttribute("href") || "").trim();
    return Boolean(h) && h !== "#" && !/^javascript:/i.test(h);
  };
  const links = items.filter((e) => e !== wordmark && !(wordmark && wordmark.contains(e)) && e.tagName === "A" && realHref(e));
  /* A phone bar that folds its links into a menu button has not dropped them. */
  const toggle = items.some(
    (e) =>
      e !== wordmark &&
      (e.hasAttribute("aria-expanded") || e.hasAttribute("aria-controls") || /menu|nav/i.test(e.getAttribute("aria-label") || "")),
  );
  const overlaps = [];
  for (let i = 0; i < items.length; i++) {
    for (let j = i + 1; j < items.length; j++) {
      const a = items[i].getBoundingClientRect();
      const b = items[j].getBoundingClientRect();
      const w = Math.min(a.right, b.right) - Math.max(a.left, b.left);
      const h = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
      if (w <= 2 || h <= 2) continue;
      const smaller = Math.min(a.width * a.height, b.width * b.height);
      if (w * h > smaller * 0.15) overlaps.push(`"${label(items[i])}" and "${label(items[j])}" by ${Math.round(w)}x${Math.round(h)}px`);
    }
  }
  /* Which of the header's links is this route, and is it marked as the one you are on. The same bar on
     every page is half of the rule; the other half is that it says where you are, and a bar that looks
     identical on all seven routes is a bar that tells the visitor nothing. */
  const samePath = (href) => {
    try {
      return new URL(href, location.href).pathname.replace(/\/+$/, "") === location.pathname.replace(/\/+$/, "");
    } catch {
      return false;
    }
  };
  const here = links.find((e) => samePath(e.getAttribute("href")));
  const other = links.find((e) => e !== here);
  const look = (e) => {
    const s = getComputedStyle(e);
    return `${s.color}|${s.fontWeight}|${s.opacity}|${s.textDecorationLine}|${s.backgroundColor}|${s.borderBottomColor}|${s.borderBottomWidth}`;
  };
  const marked = Boolean(
    here &&
      (here.getAttribute("aria-current") ||
        /\b(active|current|selected)\b/i.test(String(here.className?.baseVal ?? here.className ?? "")) ||
        (other && look(here) !== look(other))),
  );
  return {
    found: true,
    tag: bar.tagName.toLowerCase(),
    wordmark: wordmark ? label(wordmark) : null,
    links: links.map(label),
    hrefs: links.map((e) => e.getAttribute("href")),
    here: here ? label(here) : null,
    marked,
    toggle,
    overlaps,
    pinned: ["sticky", "fixed"].includes(getComputedStyle(bar).position),
  };
};

/* The accent, measured as a system rather than a swatch. The rule asks for one accent spent in at
   least four different JOBS down the page, and the way to satisfy that on paper is twelve identical
   buttons in one colour, so what is counted here is the number of distinct jobs the page's dominant
   colour does and never how often it appears. Occurrences are deduplicated by job and exact colour
   before anything is counted, which is also what stops a thousand-path illustration from deciding
   what the page's accent is. */
const accentProbe = () => {
  const shown = (e) => {
    const r = e.getBoundingClientRect();
    const s = getComputedStyle(e);
    return r.width >= 4 && r.height >= 4 && s.visibility !== "hidden" && s.display !== "none" && parseFloat(s.opacity) > 0.05;
  };
  const cv = document.createElement("canvas").getContext("2d", { willReadFrequently: true });
  const rgba = (c) => {
    cv.clearRect(0, 0, 1, 1);
    cv.fillStyle = "#000";
    cv.fillStyle = c;
    cv.fillRect(0, 0, 1, 1);
    const d = cv.getImageData(0, 0, 1, 1).data;
    return [d[0], d[1], d[2], d[3] / 255];
  };
  const hsl = ([r, g, b]) => {
    r /= 255;
    g /= 255;
    b /= 255;
    const mx = Math.max(r, g, b);
    const mn = Math.min(r, g, b);
    const l = (mx + mn) / 2;
    const d = mx - mn;
    if (d < 1e-6) return { h: 0, s: 0, l };
    const s = d / (1 - Math.abs(2 * l - 1));
    const h = mx === r ? 60 * (((g - b) / d) % 6) : mx === g ? 60 * ((b - r) / d + 2) : 60 * ((r - g) / d + 4);
    return { h: (h + 360) % 360, s, l };
  };
  /* The ground and the ink are not the accent. A cream page and a near-black page each have a
     tinted neutral everywhere, and counting it would make every page its own accent. */
  const seen = new Set();
  const hits = [];
  const note = (job, col, el) => {
    if (!col) return;
    const c = rgba(col);
    if (c[3] < 0.2) return;
    const k = hsl(c);
    if (k.s < 0.3 || k.l < 0.12 || k.l > 0.85) return;
    const key = `${job}|${col}`;
    if (seen.has(key)) return;
    seen.add(key);
    hits.push({ job, hue: k.h, col, sample: `rgb(${c[0]}, ${c[1]}, ${c[2]})`, where: (el.getAttribute("aria-label") || el.innerText || el.tagName).trim().replace(/\s+/g, " ").slice(0, 24) });
  };
  for (const el of document.querySelectorAll("*")) {
    if (!shown(el)) continue;
    const s = getComputedStyle(el);
    const r = el.getBoundingClientRect();
    const area = r.width * r.height;
    if ([...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim().length > 1)) note("text", s.color, el);
    const isButton = /^(BUTTON|A)$/.test(el.tagName) || el.getAttribute("role") === "button";
    note(isButton ? "button" : area >= 25000 ? "panel" : "mark", s.backgroundColor, el);
    for (const side of ["Top", "Right", "Bottom", "Left"]) {
      if (parseFloat(s[`border${side}Width`]) >= 1 && s[`border${side}Style`] !== "none") note("border", s[`border${side}Color`], el);
    }
    if (parseFloat(s.outlineWidth) >= 1 && s.outlineStyle !== "none") note("border", s.outlineColor, el);
    if (el.ownerSVGElement || el.tagName.toLowerCase() === "svg") {
      if (s.fill && s.fill !== "none") note("drawing", s.fill, el);
      if (s.stroke && s.stroke !== "none") note("drawing", s.stroke, el);
    }
  }
  /* Grouped by hue, because one accent is rarely one hex: a hover fill, a tint band and a solid
     panel are the same colour doing three jobs at three lightnesses. */
  const buckets = new Map();
  for (const h of hits) {
    const key = (Math.round(h.hue / 30) * 30) % 360;
    if (!buckets.has(key)) buckets.set(key, []);
    buckets.get(key).push(h);
  }
  /* Which hue is the page's accent is decided on the chrome it is spent on and never on the art: a
     drawing or a photograph has a palette of its own, and the hue an illustration happens to use
     most is not the colour the page is spending. Once the accent is chosen, what it does inside the
     art counts as one of its jobs like any other. */
  const spent = (arr) => arr.filter((h) => h.job !== "drawing").length;
  const anySpend = [...buckets.values()].some((arr) => spent(arr) > 0);
  let best = null;
  for (const [hue, arr] of buckets) {
    const jobs = [...new Set(arr.map((h) => h.job))];
    const rank = anySpend ? spent(arr) : arr.length;
    const cand = { hue, jobs, uses: arr.length, rank, sample: (arr.find((h) => h.job !== "drawing") || arr[0]).sample, where: [...new Set(arr.map((h) => `${h.job} on "${h.where}"`))].slice(0, 5) };
    if (!best || cand.rank > best.rank || (cand.rank === best.rank && cand.jobs.length > best.jobs.length) || (cand.rank === best.rank && cand.jobs.length === best.jobs.length && cand.uses > best.uses)) best = cand;
  }
  /* Every hue the page carries, not only the winning one, so another route can be asked whether the
     site's accent is present on it at all. A route that spends it less is not the failure; a route
     where it has vanished is. */
  const allHues = [...buckets.keys()];
  return best ? { ...best, hues: buckets.size, allHues } : { hue: null, jobs: [], uses: 0, hues: 0, sample: null, where: [], allHues };
};

/* Every route the site's own furniture points at. The header and the footer are where a visitor goes
   next, so between them they are the route map the site actually ships, whatever a sitemap file says.
   Links hidden inside a closed phone menu count: they are still routes. */
const navProbe = () => {
  const zones = [
    ["header", "header, [role=banner], nav, [role=navigation]"],
    ["footer", "footer, [role=contentinfo]"],
  ];
  const found = [];
  const seen = new Set();
  for (const [zone, sel] of zones) {
    for (const box of document.querySelectorAll(sel)) {
      for (const a of box.querySelectorAll("a[href]")) {
        const href = a.getAttribute("href");
        const key = `${zone}|${href}`;
        if (seen.has(key)) continue;
        seen.add(key);
        found.push({ zone, href, text: (a.getAttribute("aria-label") || a.innerText || href || "").trim().replace(/\s+/g, " ").slice(0, 28) });
      }
    }
  }
  return found;
};

/* What a page served for a route that does not exist actually says. A framework default 404 on an
   otherwise designed site is the clearest possible signal that nobody finished it, so it is read off
   the rendered page rather than assumed from the status code. */
const notFoundProbe = () => {
  const text = (document.body.innerText || "").replace(/\s+/g, " ").trim();
  const links = [...document.querySelectorAll("a[href]")];
  const home = links.some((a) => {
    try {
      const u = new URL(a.getAttribute("href"), location.href);
      return u.origin === location.origin && (u.pathname.replace(/\/+$/, "") === "" || /home|back|start/i.test(a.innerText || ""));
    } catch {
      return false;
    }
  });
  return { text: text.slice(0, 240), chars: text.length, links: links.length, home, sheets: document.styleSheets.length, title: document.title };
};

async function open(target, viewport, extra = {}) {
  const ctx = await browser.newContext({ viewport, ...extra });
  const page = await ctx.newPage();
  const errors = [];
  const bad = [];
  page.on("pageerror", (e) => errors.push(String(e).slice(0, 90)));
  page.on("console", (m) => m.type() === "error" && !/favicon|Failed to load resource/.test(m.text()) && errors.push(m.text().slice(0, 90)));
  page.on("response", (r) => r.status() >= 400 && !/favicon/.test(r.url()) && bad.push(`${r.status()} ${r.url().slice(0, 70)}`));
  const response = await page.goto(target, { waitUntil: "load", timeout: 30000 });
  await page.waitForTimeout(2200);
  return { ctx, page, errors, bad, status: response ? response.status() : null };
}

/* One route, measured end to end: the phone pass, the desktop pass and the dark pass, with every gate
   above run against it. `sub` is true for a route reached from the front page's header or footer, which
   turns off the gates that only mean something on a landing page (the hero band, the display-size
   headline, the consumer layer) and leaves every gate that means something anywhere (sideways scroll,
   tiny type, tap targets, console errors, placeholders, dead links, broken images, contrast). The
   identity of a route is returned rather than judged here, because a header, a type pair and an accent
   can only be judged against the other routes. */
async function checkRoute(target, { sub = false, prefix = "", pageSurface = surface, noVisualJob = false } = {}) {
  fails = [];
  warns = [];
  facts = [];
  shots = [];
  let found = {};
  try {
    /* Phone, light: the layout, the sizes and the words. */
    const phone = await open(target, { width: 390, height: 844 }, { isMobile: true, hasTouch: true, deviceScaleFactor: 2 });
    const m = await phone.page.evaluate(probe, true);
    /* Measured here, judged with the desktop one further down, so the header is one gate and not two. */
    const headerPhone = await phone.page.evaluate(headerProbe);
    await phone.page.screenshot({ path: path.join(out, `${prefix}phone-top.png`) });
    shots.push(path.join(out, `${prefix}phone-top.png`));
    const h = await phone.page.evaluate(() => document.documentElement.scrollHeight);
    for (const [i, f] of [0.35, 0.7].entries()) {
      await phone.page.evaluate((y) => window.scrollTo(0, y), h * f);
      await phone.page.waitForTimeout(900);
      const p = path.join(out, `${prefix}phone-${i + 1}.png`);
      await phone.page.screenshot({ path: p });
      shots.push(p);
    }
    if (m.overflow > 0) fail(`The page scrolls sideways on a phone (${m.overflow}px too wide at 390px). Find the element wider than the screen and make it fit.`);
    const tiny = (m.smallBody ?? []).filter((x) => x.size < 14);
    const snug = (m.smallBody ?? []).filter((x) => x.size >= 14);
    if (tiny.length) fail(`Body text is under 14px on a phone: ${list(tiny.map((x) => x.text), 3)}. Body copy is 16px or more.`);
    if (snug.length) warns.push(`Text under 16px on a phone: ${list(snug.map((x) => x.text), 3)}.`);
    if (m.smallTargets?.length) fail(`Tap targets under 44px on a phone: ${list(m.smallTargets, 5)}. Give each at least 44px of height and width.`);
    const errs = [...phone.errors, ...phone.bad];
    if (errs.length) fail(`The page logs errors or failed requests: ${list(errs, 4)}.`);
    await phone.ctx.close();

    /* Desktop, light: first screen, pointer, scroll story, motion, and the shots to look at. */
    const desk = await open(target, { width: 1440, height: 900 });
    const d = await desk.page.evaluate(probe, false);
    const H = await desk.page.evaluate(() => document.documentElement.scrollHeight);
    if (d.overflow > 0) fail(`The page scrolls sideways at 1440px (${d.overflow}px too wide).`);
    if (d.emDashes) fail(`There are ${d.emDashes} em dashes in the visible text. Use a comma, a colon or a full stop.`);
    if (d.placeholders.length) fail(`Placeholder text is showing: ${d.placeholders.join(", ")}.`);
    if (d.deadLinks.length) fail(`Links that go nowhere (href "#" or none): ${list(d.deadLinks)}. Point each at a real place or make it a button.`);
    if (d.genericButtons.length) fail(`Generic button copy: ${list(d.genericButtons)}. Name what happens next.`);
    if (d.brokenImages.length) fail(`Images that did not load: ${list(d.brokenImages)}.`);
    if (d.drawnImages.length) fail(`Hand-drawn SVG is standing in for real imagery: ${list(d.drawnImages)}. You wrote an SVG and used it as if it were a photograph or a product shot. Ask the user for the real material (photographs, a document, a prototype, a dataset, a map), or build the section around the method and the evidence instead, and say which sections are waiting on them.`);
    if (d.fontErrors.length) fail(`Fonts that failed to load: ${list(d.fontErrors)}.`);
    if (!d.h1) fail("The page has no h1 headline.");
    if (d.noAlt > 0) warns.push(`${d.noAlt} image(s) have no alt attribute (use alt="" for decoration).`);
    const wordCap = audience === "b2c" && pageSurface === "landing" ? 300 : null;
    if (wordCap && d.words > wordCap) fail(`The visible copy is ${d.words} words (main.innerText, hidden panels included) and a page for consumers is 300 or fewer. Cut ${d.words - wordCap} words by replacing text with something to touch, not by stripping sections bare.`);
    facts.push(`${d.words} words`, `headline "${(d.h1 ?? "").replace(/\s+/g, " ")}" in ${d.h1Font ?? "?"}`, `${H}px tall`);

    const hero = await desk.page.evaluate(() => {
      const vw = innerWidth;
      const vh = innerHeight;
      let best = 0;
      for (const e of document.querySelectorAll("canvas, video, img, svg, iframe, picture")) {
        const r = e.getBoundingClientRect();
        const w = Math.max(0, Math.min(r.right, vw) - Math.max(r.left, 0));
        const hh = Math.max(0, Math.min(r.bottom, vh) - Math.max(r.top, 0));
        best = Math.max(best, (w * hh) / (vw * vh));
      }
      return best;
    });
    facts.push(`biggest visual fills ${Math.round(hero * 100)}% of the first screen`);

    /* The hero that reads as "words on the side, a small effect panel, and a pile of little captions".
       It passed every earlier check: the scene covered 52% of the first screen, the copy was under the
       word cap, and the page still had nothing to read, because "say less" had been met by cutting each
       line's size rather than the number of lines, and "the biggest thing is something to look at" had
       been met by shrinking the headline. Both are measurable, so measure them. */
    const type = await desk.page.evaluate(() => {
      const vw = innerWidth;
      const vh = innerHeight;
      const onFirstScreen = (e) => {
        const r = e.getBoundingClientRect();
        return r.top < vh && r.bottom > 0 && r.width > 0 && r.height > 0;
      };
      const h1 = document.querySelector("h1");
      const h1Size = h1 ? parseFloat(getComputedStyle(h1).fontSize) : 0;

      /* Is the first screen's main visual the GROUND under the type, or a band stacked above and below
         it? Area alone cannot tell those apart: a 44svh strip running the full width covers half the
         screen and is still a panel with the headline sitting outside it. So measure the two things that
         separate a ground from a panel: does it reach the left and right edges and most of the height,
         and does the headline actually sit on top of it. */
      let scene = null;
      let best = 0;
      for (const e of document.querySelectorAll("canvas, video, img, svg, iframe, picture")) {
        const r = e.getBoundingClientRect();
        const w = Math.max(0, Math.min(r.right, vw) - Math.max(r.left, 0));
        const hh = Math.max(0, Math.min(r.bottom, vh) - Math.max(r.top, 0));
        const area = (w * hh) / (vw * vh);
        if (area > best) {
          best = area;
          scene = { left: r.left, right: r.right, top: r.top, bottom: r.bottom, w, h: hh };
        }
      }
      let bleed = null;
      if (scene) {
        const h1r = h1 ? h1.getBoundingClientRect() : null;
        bleed = {
          widthPct: Math.round((scene.w / vw) * 100),
          heightPct: Math.round((scene.h / vh) * 100),
          toEdges: scene.left <= 2 && scene.right >= vw - 2,
          /* Do the headline's and the scene's rectangles overlap at all? */
          underType: Boolean(
            h1r &&
              h1r.left < scene.right &&
              h1r.right > scene.left &&
              h1r.top < scene.bottom &&
              h1r.bottom > scene.top,
          ),
        };
      }
      /* A run is an element that owns visible text of its own, outside the navigation, where small type
         is ordinary. Counted once per element, so one paragraph is one run and not its word count. */
      let small = 0;
      const samples = [];
      for (const e of document.querySelectorAll("body *")) {
        if (e.closest("nav, header, [role=navigation], footer")) continue;
        if (!onFirstScreen(e)) continue;
        const own = [...e.childNodes]
          .filter((n) => n.nodeType === 3)
          .map((n) => n.textContent.trim())
          .join(" ")
          .trim();
        if (own.length < 2) continue;
        const size = parseFloat(getComputedStyle(e).fontSize);
        if (size > 0 && size < 16) {
          small += 1;
          if (samples.length < 4) samples.push(`${Math.round(size)}px "${own.slice(0, 28)}"`);
        }
      }
      return { h1Size: Math.round(h1Size), small, samples, bleed };
    });
    facts.push(
      `h1 is ${type.h1Size}px at 1440`,
      `${type.small} run(s) of text under 16px on the first screen`,
      type.bleed
        ? `hero visual ${type.bleed.widthPct}% wide and ${type.bleed.heightPct}% tall, ${type.bleed.toEdges ? "edge to edge" : "inset from the edges"}, headline ${type.bleed.underType ? "sits on it" : "sits outside it"}`
        : "no hero visual found",
    );
    /* Only the BAND is a failure. A visual that runs the full width with the type stacked above and
       below it is a strip with an effect in it. A visual holding one side while the type holds the other
       is "split to the edge", which the bar asks for by name, so it is judged on width, not on overlap. */
    if (pageSurface === "landing" && type.bleed && !type.bleed.underType && type.bleed.widthPct >= 95) {
      fail(
        `The first screen's main visual is a band, not the ground: it is ${type.bleed.widthPct}% wide and ` +
          `${type.bleed.heightPct}% tall, and the headline sits outside it entirely. Stacking a headline, then a ` +
          `strip of scene, then some captions covers half the screen by area and still reads as type on a flat page ` +
          `with an effect panel dropped into it, which is the single thing most often called vibe-coded about a hero. ` +
          `Run the scene to all four edges of the first screen and set the headline on top of it at display scale.`,
      );
    } else if (
      pageSurface === "landing" &&
      type.bleed &&
      (!type.bleed.toEdges || type.bleed.heightPct < 70)
    ) {
      warns.push(
        `The hero visual is ${type.bleed.widthPct}% wide and ${type.bleed.heightPct}% tall${type.bleed.toEdges ? "" : " and inset from the edges"}. A scene that is the ground runs to all four edges of the first screen.`,
      );
    }
    if (pageSurface === "landing" && type.h1Size > 0 && type.h1Size < 40) {
      fail(
        `The headline is ${type.h1Size}px at 1440, and a landing page's headline runs from 40px to over 200px. ` +
          `A hero whose type has been shrunk so a visual can be "the biggest thing on the screen" is the failure ` +
          `that rule exists to prevent, not the way to satisfy it: the scene is the ground, and the headline sits ` +
          `on it at display scale. Set the scene full bleed behind and around the type, and put the headline back up.`,
      );
    }
    if (!sub && type.small >= 4) {
      fail(
        `The first screen carries ${type.small} separate runs of text under 16px (${type.samples.join("; ")}). ` +
          `That is copy fragmented into little labels, chips, counts and captions dotted around the visual, which is ` +
          `what "say less" produces when it is read as a word count alone. Say less means fewer things to read, each ` +
          `one larger. The first screen holds the headline at display scale, at most one supporting line, and the one ` +
          `action, and nothing else on it is set below 16px.`,
      );
    } else if (!sub && type.small === 3) {
      warns.push(
        `Three runs of text under 16px on the first screen (${type.samples.join("; ")}). One more and the hero reads as a visual surrounded by little captions.`,
      );
    }

    /* The header, at both widths. Three ways a page fails this and all three are measurable: there is
       no bar at all, the bar is there but carries no wordmark or nothing to click, and the bar is
       there with its items sitting on top of each other. The last one is why existence alone is not
       the check: a nav whose pills overlap into visible vertical steps has a header in the markup and
       a broken one on the screen. */
    const headerDesk = await desk.page.evaluate(headerProbe);
    if (pageSurface === "landing") {
      for (const [width, bar] of [["1440", headerDesk], ["390", headerPhone]]) {
        const phoneWidth = width === "390";
        if (!bar || !bar.found) {
          facts.push(`no header at ${width}`);
          fail(
            `There is no header at ${width}: no visible header, nav or banner element sits across the top of the page. ` +
              `A landing page with no header reads as unfinished before anyone reads a word, and "it is a quiet page" is ` +
              `not a reason to leave it out, because quiet pages have headers too. Put a wordmark on the left, two to ` +
              `five real links, and the one action on the right. A mark alone in a corner is not a header. Search the ` +
              `catalogue for navigation before writing one.`,
          );
          continue;
        }
        const enough = bar.links.length >= 2 || (phoneWidth && bar.toggle && bar.links.length >= 1);
        facts.push(
          `header at ${width}: ${bar.tag}${bar.pinned ? " pinned" : ""}, wordmark ${bar.wordmark ? `"${bar.wordmark}"` : "none"}, ` +
            `${bar.links.length} link(s)${bar.toggle ? " plus a menu button" : ""}, ${bar.overlaps.length} overlapping pair(s)`,
        );
        if (!bar.wordmark || !enough) {
          fail(
            `The header at ${width} is not a header yet: ${bar.wordmark ? `wordmark "${bar.wordmark}"` : "no wordmark on the left"}, ` +
              `${bar.links.length} real link(s)${bar.links.length ? ` (${list(bar.links, 5)})` : ""}${bar.toggle ? ", plus a menu button" : ""}. ` +
              `It needs a wordmark on the left, two to five real links, and the one action on the right, and it is the same bar at ` +
              `every screen width: a bar that quietly drops its links on a phone without folding them into a menu button has lost ` +
              `them. Draw the wordmark as type in the display face, or as a small mark whose meaning you can state.`,
          );
        }
        if (bar.overlaps.length) {
          fail(
            `The header's items sit on top of each other at ${width}: ${list(bar.overlaps, 4)}. Overlapping nav items read as ` +
              `visible vertical steps or as pills colliding, which is the first thing anyone sees on the page and is a broken ` +
              `header rather than a styled one. Lay the bar out in one row with a flex gap, let it wrap on purpose or fold into a ` +
              `menu button, and check the rectangles at both widths.`,
          );
        }
      }
    }

    /* The floor, for every audience: a page, not a document. Five axes, and a page that scores one or
       fewer has no visual world at all. A flat Econi build scored zero on all five; allui's own site and
       Linear score four. Scrolled once first, because motion that only runs on scroll counts. */
    await desk.page.evaluate(() => window.scrollTo(0, innerHeight * 2));
    await desk.page.waitForTimeout(1100);
    const moved = await desk.page.evaluate(
      () => [...document.querySelectorAll("*")].filter((e) => { const t = getComputedStyle(e).transform; return t !== "none" && t !== "matrix(1, 0, 0, 1, 0, 0)"; }).length,
    );
    await desk.page.evaluate(() => window.scrollTo(0, 0));
    await desk.page.waitForTimeout(400);
    const world = [
      d.bigMedia >= 2,
      d.paintPct >= 25,
      d.scene >= 1,
      d.keyframes >= 3 || d.anims >= 6,
      moved >= 5,
    ];
    const score = world.filter(Boolean).length;
    facts.push(`visual world ${score}/5 (${d.bigMedia} visuals at size, biggest painted area ${d.paintPct}%, ${d.scene} canvas or video, ${d.keyframes} keyframes, ${moved} elements moving)`);
    /* On a route that genuinely has no visual job, a privacy policy, a contact page, a 404, this is a
       warning: those pages are finished when they are on the system and legible. Every other route,
       docs, pricing, solutions, resources, has the same visual job as the front page and keeps the fail. */
    if (score <= 1 && sub && noVisualJob)
      warns.push(
        `This route is flat (visual world ${score}/5: ${d.bigMedia} visuals at any real size, ${d.scene} canvas or video, ${d.paintPct}% painted, ${d.keyframes} keyframes, ${moved} elements moving). A page with no visual job of its own is allowed to be quiet, which is why this is a warning, but it still carries the site's header, type, accent, radius and border weight.`,
      );
    else if (score <= 1)
      fail(
        `There is no page here, only a document: ${d.bigMedia} visuals at any real size, ${d.scene} canvas or video, ${d.paintPct}% of a screen with anything painted behind it, ${d.keyframes} keyframes and ${moved} elements moving on scroll. Headings, body text, rules and form controls on default white is the one outcome these rules exist to prevent, and no layer licenses it. Give the page a visual world: a background or scene from the catalogue behind the first screen, imagery or data at full-bleed scale, a ground chosen on purpose rather than white by omission, an accent used at scale, a display face with a voice, and motion that arrives as the visitor reads. Restraint means one strong idea committed to, never no idea.`,
      );
    else if (score === 2) warns.push(`The page is close to flat (visual world ${score}/5). One more committed idea, a real background or imagery at scale, would carry it.`);

    /* The material count, at every audience. Real pages carry four or more image and video files; the
       page this was written for carried none, and that single number separated it from every site
       anyone calls good. Zero is a FAIL, because it is never a near miss. */
    facts.push(`${d.realMedia} image or video files on the page`);
    if (d.realMedia === 0 && d.scene === 0 && sub && noVisualJob)
      warns.push(
        `No image or video file loads on this route and there is no canvas or video either. A route with no visual job of its own can be type and rules, so this is a warning rather than a failure, but check it is on the site's system and not the browser's defaults.`,
      );
    else if (d.realMedia === 0 && d.scene === 0)
      fail(
        `There is nothing on this page to look at: no image or video file loads anywhere on it, and no canvas or video either. Measured on real pages at this width, every one anyone calls good carries four or more (a personal site 5, forsemus.org 5, linear.app 8, supabase.com 12, resend.com 10) and the flat page this check was written for carried zero. There are two ways to fix it and you need at least one. Ask the user what real material exists, in one short list, and say what each will become on the page: photographs of the place, the people, the work or the thing; a recording or screenshots of anything running; documents, scans or reports they wrote; a dataset; a map; partners who really are partners. Or, where there is genuinely nothing to photograph, take the page's art from the catalogue and run a background, scene, shader, dithered field, 3D piece or image treatment at the size of a screen, re-skinned to the page. This is not a rule about writing less: the good pages above run from 619 to 2258 words.`,
      );
    else if (d.realMedia === 0)
      warns.push(`No image or video file loads on the page: its only visual is ${d.scene} canvas or video element. One real photograph, recording or document from the subject would do more than any effect. Ask the user what exists.`);

    /* One drawing language, and the page is drawn in it. The material floor above already counted the
       images, canvases, videos and inline SVGs that reach the size of a picture, so this reads that
       number rather than measuring it again. A hard fail would be too strong here: a page that is
       genuinely type led, a masthead and a scale and nothing else, is a real answer. A warning that
       names the gap is not. */
    if (pageSurface === "landing" && d.bigMedia === 0)
      warns.push(
        `Nothing on this page is drawn: not one image, canvas, video or inline SVG anywhere on it reaches the size of a picture ` +
          `(${d.realMedia} image or video file(s), ${d.scene} canvas or video). A type led page is a real answer, which is why ` +
          `this is a warning, but if that is not what this page is then decide what its pictures are made of before you make any ` +
          `(isometric or axonometric line art, flat vector scenes, technical diagrams and exploded views, photographic collage, ` +
          `pixel or voxel objects, screenshots in one consistent frame) and draw every picture on the page that way, in the ` +
          `page's own palette, from catalogue 3D, scene, particle, image and texture pieces re-skinned to it.`,
      );

    /* The accent, after a scroll through the whole page so that anything which arrives on scroll is
       mounted and visible when it is counted. */
    for (let y = 0; y < H; y += 800) {
      await desk.page.evaluate((v) => window.scrollTo(0, v), y);
      await desk.page.waitForTimeout(160);
    }
    await desk.page.evaluate(() => window.scrollTo(0, 0));
    await desk.page.waitForTimeout(500);
    const accent = await desk.page.evaluate(accentProbe);
    facts.push(
      accent.hue === null
        ? "no accent colour anywhere on the page"
        : `accent near hue ${accent.hue}deg ${accent.sample} in ${accent.jobs.length} job(s): ${accent.jobs.join(", ")}`,
    );
    if (pageSurface === "landing" && accent.jobs.length < 3) {
      fail(
        `The page's accent does ${accent.jobs.length === 0 ? "no job at all" : `only ${accent.jobs.length} job(s)`}` +
          `${accent.hue === null ? "" : ` (${accent.sample}: ${accent.where.join(", ")})`}. That is a colour, not an identity, ` +
          `and it is what a page looks like when it kept the default theme of whatever it was built with. Pick one accent from ` +
          `the subject and spend it in at least four different jobs down the page, so a reader could name the page's colour from ` +
          `memory: the logo mark itself; one full-saturation panel, the only one on the page, which is where the eye goes; an ` +
          `underline or highlight behind the single phrase that matters; ticks, rules and progress marks that draw as something ` +
          `succeeds; the fill of one button; a tint band behind alternating sections. Jobs are counted, not occurrences, so the ` +
          `same colour on twelve identical buttons is still one job. Pair it with exactly one contrast or failure hue if the ` +
          `subject needs one, and never a third.`,
      );
    } else if (pageSurface === "landing" && accent.jobs.length === 3) {
      warns.push(
        `The accent does three jobs (${accent.jobs.join(", ")}). The bar is four, so one more, a tint band behind a section, a ` +
          `highlight behind the phrase that matters or the mark itself, would make it the page's colour rather than a detail in it.`,
      );
    }

    if (audience === "b2c" && !sub) {
      if (pageSurface === "landing" && hero < 0.3) fail(`Nothing visual fills the first screen (the biggest image, canvas or scene covers ${Math.round(hero * 100)}% of it). A consumer page opens on a signature object or scene filling at least a third of the screen.`);
      await desk.page.mouse.move(200, 300);
      await desk.page.waitForTimeout(500);
      const a = hash(await desk.page.screenshot());
      await desk.page.mouse.move(1100, 600, { steps: 12 });
      await desk.page.waitForTimeout(700);
      const b = hash(await desk.page.screenshot());
      await desk.page.mouse.move(400, 700, { steps: 12 });
      await desk.page.waitForTimeout(700);
      const c = hash(await desk.page.screenshot());
      const pointerFrames = new Set([a, b, c]).size;
      facts.push(`first screen differs in ${pointerFrames} of 3 pointer positions`);
      if (pointerFrames < 2) fail("The first screen does not answer the pointer: three pointer positions gave the same picture. The signature object or the hero must react to the mouse.");

      const stories = await desk.page.evaluate(() => [...document.querySelectorAll("*")].filter((e) => getComputedStyle(e).position === "sticky" && e.parentElement && e.parentElement.getBoundingClientRect().height > innerHeight * 1.8 && e.getBoundingClientRect().height > innerHeight * 0.5).map((e) => { const r = e.parentElement.getBoundingClientRect(); return { top: Math.round(r.top + scrollY), height: Math.round(r.height) }; }));
      if (pageSurface === "landing") {
        if (!stories.length) fail("There is no pinned scroll story (a sticky stage inside a section at least twice the screen tall, with the artifact changing as you scroll).");
        else {
          const s0 = stories[0];
          const seen = new Set();
          for (let k = 0; k <= 6; k++) {
            await desk.page.evaluate((y) => window.scrollTo(0, y), s0.top + (s0.height - 900) * (k / 6));
            await desk.page.waitForTimeout(650);
            seen.add(hash(await desk.page.screenshot()));
          }
          facts.push(`pinned story shows ${seen.size} of 7 different frames`);
          if (seen.size < 4) fail(`The pinned scroll story barely changes: ${seen.size} different frames across its length. The artifact must change through three to five states as scroll advances.`);
        }
      }
      await desk.page.evaluate(() => window.scrollTo(0, 0));
      await desk.page.waitForTimeout(400);
      let moving = 0;
      let screens = 0;
      for (let y = 0; y < H; y += 700) {
        await desk.page.evaluate((v) => window.scrollTo(0, v), y);
        await desk.page.waitForTimeout(180);
        const alive = await desk.page.evaluate(() => document.getAnimations().length + [...document.querySelectorAll("*")].filter((e) => { const t = getComputedStyle(e).transform; return t !== "none" && t !== "matrix(1, 0, 0, 1, 0, 0)"; }).length);
        screens++;
        if (alive > 0) moving++;
      }
      facts.push(`motion on ${moving} of ${screens} screens`);
      if (screens && moving / screens < 0.6) fail(`Only ${moving} of ${screens} screens show any motion. Every section of a consumer page needs its own defining motion.`);
      await desk.page.evaluate(() => window.scrollTo(0, 0));
      await desk.page.waitForTimeout(500);
    }
    const top = path.join(out, `${prefix}desktop-top.png`);
    const full = path.join(out, `${prefix}desktop-full.png`);
    await desk.page.screenshot({ path: top });
    await desk.page.screenshot({ path: full, fullPage: true });
    shots.unshift(top, full);
    if (d.unreadable.length) fail(`Text that cannot be read against its ground (under 3:1): ${list(d.unreadable)}.`);
    if (d.faint.length) warns.push(`Low contrast (under 4.5:1): ${list(d.faint)}.`);
    const deskErrs = [...desk.errors, ...desk.bad];
    if (deskErrs.length && !fails.some((f) => f.startsWith("The page logs"))) fail(`The page logs errors or failed requests: ${list(deskErrs, 4)}.`);
    await desk.ctx.close();

    /* Dark: the same page again, in case it follows the system theme and breaks. */
    const dark = await open(target, { width: 1440, height: 900 }, { colorScheme: "dark" });
    const k = await dark.page.evaluate(probe, false);
    const darkTop = path.join(out, `${prefix}desktop-dark.png`);
    await dark.page.screenshot({ path: darkTop });
    shots.push(darkTop);
    if (k.unreadable.length) fail(`In dark mode, text that cannot be read against its ground (under 3:1): ${list(k.unreadable)}.`);
    if (k.overflow > 0) fail(`The page scrolls sideways in dark mode (${k.overflow}px).`);
    await dark.ctx.close();
    /* The route's identity, handed back for the cross-route gates to compare. */
    found = {
      header: { desk: headerDesk, phone: headerPhone },
      accent,
      h1: d.h1,
      h1Font: d.h1Font,
      bodyFont: d.bodyFont,
      realMedia: d.realMedia,
      scene: d.scene,
      status: desk.status,
    };
  } catch (e) {
    /* What a route that will not open means is the caller's decision: on the base URL the whole run
       cannot proceed, on a route reached from the navigation it is that route's own failure and the
       rest of the site still gets checked. */
    throw new Error(String(e.message ?? e).split("\n")[0]);
  }
  return { target, prefix, sub, noVisualJob, fails, warns, facts, shots, ...found };
}

/* A route whose job is to be read and nothing else: a privacy policy, a contact page, a sign-in, a 404.
   These are finished when they are on the site's system and legible, so the two gates that ask a page
   to be worth looking at become warnings on them. Every other route, docs, pricing, solutions,
   resources, changelog, has the same visual job as the front page and keeps the failure. */
const hasNoVisualJob = (p) =>
  /(privacy|terms|legal|cookie|imprint|licen[cs]e|contact|about|404|not-found|sign-?in|log-?in|sign-?up|register|account|settings)/i.test(p);
const routePath = (u) => new URL(u).pathname.replace(/\/+$/, "") || "/";
const slug = (u) => {
  const p = routePath(u).replace(/^\/+/, "");
  return `${p ? p.replace(/[^a-z0-9]+/gi, "-").toLowerCase().slice(0, 28) : "home"}-`;
};
/* Hues are bucketed every 30 degrees and 350 is next door to 10, so the distance wraps. */
const hueGap = (a, b) => {
  const d = Math.abs(a - b) % 360;
  return Math.min(d, 360 - d);
};

const routes = [];
const crossFails = [];
const crossWarns = [];
const crossFacts = [];

let base;
try {
  base = await checkRoute(url, site ? { prefix: slug(url) } : {});
} catch (e) {
  await browser.close();
  unavailable(`The page could not be opened at ${url}: ${String(e.message ?? e).split("\n")[0]}. Start the built app first, then run this again.`);
}
routes.push(base);

if (site) {
  const origin = new URL(url).origin;
  let nav = [];
  try {
    const reader = await open(url, { width: 1440, height: 900 });
    nav = await reader.page.evaluate(navProbe);
    await reader.ctx.close();
  } catch (e) {
    crossWarns.push(`The header and footer links could not be read (${String(e.message ?? e).split("\n")[0]}).`);
  }

  /* Same-origin routes only. Another company's site is not this site's to hold to this standard, and
     fetching it would tell the owner of that site who is checking. In-page anchors are not routes. */
  const offsite = new Set();
  const seen = new Set([routePath(url)]);
  const wanted = [];
  for (const l of nav) {
    const raw = (l.href || "").trim();
    if (!raw || raw.startsWith("#") || /^(mailto:|tel:|javascript:)/i.test(raw)) continue;
    let u;
    try {
      u = new URL(raw, url);
    } catch {
      continue;
    }
    if (!/^https?:$/.test(u.protocol)) continue;
    if (u.origin !== origin) {
      offsite.add(u.host);
      continue;
    }
    const key = routePath(u.href);
    if (seen.has(key)) continue;
    seen.add(key);
    wanted.push({ url: `${origin}${u.pathname}`, path: key, text: l.text, zone: l.zone, status: null });
  }

  /* Nothing in the navigation leads nowhere. Every same-origin target is asked for its status, even the
     ones past the crawl cap, because a dead nav link is a placeholder shipped live and costs one
     request to find. */
  for (const r of wanted) {
    try {
      const res = await fetch(r.url, { redirect: "follow" });
      r.status = res.status;
    } catch (e) {
      r.status = 0;
      r.why = String(e.message ?? e).split("\n")[0];
    }
  }
  const dead = wanted.filter((r) => r.status === 0 || r.status >= 400);
  if (dead.length)
    crossFails.push(
      `${dead.length} link(s) in the header or footer lead nowhere: ${list(dead.map((r) => `${r.zone} "${r.text}" to ${r.path} answers ${r.status === 0 ? r.why : r.status}`), 5)}. ` +
        `Every header and footer link resolves to a real page. A link into a route that does not exist is a placeholder shipped live, ` +
        `the same failure as href="#", and it is the one a visitor finds first because the navigation is what they click.`,
    );

  const budget = Math.max(0, maxRoutes - 1);
  const take = wanted.filter((r) => r.status > 0 && r.status < 400).slice(0, budget);
  crossFacts.push(
    `${wanted.length} same-origin route(s) in the header and footer, ${take.length} opened (cap ${maxRoutes} including the front page)`,
  );
  if (offsite.size) crossFacts.push(`${offsite.size} offsite host(s) linked and not fetched: ${[...offsite].slice(0, 5).join(", ")}`);
  const over = wanted.filter((r) => r.status > 0 && r.status < 400).slice(budget);
  if (over.length)
    crossWarns.push(
      `${over.length} route(s) were not opened because the crawl stops at ${maxRoutes}: ${list(over.map((r) => r.path), 6)}. Raise it with --max-routes, or run the check on those pages one at a time.`,
    );

  for (const r of take) {
    try {
      routes.push(await checkRoute(r.url, { sub: true, prefix: slug(r.url), pageSurface: "subpage", noVisualJob: hasNoVisualJob(r.path) }));
    } catch (e) {
      routes.push({ target: r.url, sub: true, fails: [`This route would not open: ${String(e.message ?? e).split("\n")[0]}.`], warns: [], facts: [], shots: [] });
    }
  }

  /* The 404, asked for on purpose rather than hoped for. */
  const missing = new URL(`/allui-route-that-does-not-exist-${Date.now().toString(36)}`, url).href;
  try {
    const nf = await open(missing, { width: 1440, height: 900 });
    const html = await nf.page.content();
    const seen404 = await nf.page.evaluate(notFoundProbe);
    const bar = await nf.page.evaluate(headerProbe);
    const shot = path.join(out, "route-404.png");
    await nf.page.screenshot({ path: shot });
    await nf.ctx.close();
    routes.push({ target: missing, sub: true, is404: true, fails: [], warns: [], facts: [], shots: [shot] });
    const here = routes[routes.length - 1];
    here.facts.push(
      `answers ${nf.status}, ${seen404.chars} characters of text, ${seen404.links} link(s), ${seen404.sheets} stylesheet(s), header ${bar.found ? "present" : "missing"}, a way home ${seen404.home ? "yes" : "no"}`,
    );
    const defaults = [
      [/this page could not be found/i, "the Next.js default 404"],
      [/404: NOT_FOUND/i, "the Vercel default 404"],
      [/DEPLOYMENT_NOT_FOUND|NOT_FOUND\b[\s\S]{0,80}\bID:/i, "a hosting platform's default 404"],
      [/cannot (get|post|put|delete) \//i, "the Express default 404"],
      [/the requested url was not found on this server/i, "the Apache default 404"],
      [/nginx\/\d|<hr><center>nginx/i, "the nginx default 404"],
      [/<address>Apache\//i, "the Apache default 404"],
      [/the resource you are looking for has been removed/i, "the IIS default 404"],
      [/did not match any routes|failed to load url/i, "a router or dev server default 404"],
    ];
    const hit = defaults.find(([re]) => re.test(html) || re.test(seen404.text) || re.test(seen404.title));
    if (hit)
      here.fails.push(
        `The page served for a route that does not exist is ${hit[1]} ("${seen404.text.slice(0, 90)}"). A framework default 404 on an ` +
          `otherwise designed site is the clearest possible signal that nobody finished it, and it is the one page a visitor reaches ` +
          `by accident rather than on purpose. Build it on the site's own system, with the same header, type and accent, and give it ` +
          `one way back.`,
      );
    else if (!bar.found && seen404.chars < 200)
      here.fails.push(
        `The page served for a route that does not exist is a bare page: ${seen404.chars} characters of text, ${seen404.links} link(s) ` +
          `and no header ("${seen404.text.slice(0, 90)}"). Put it on the site's system, with the same header, type pair and accent as ` +
          `every other route, and one way back.`,
      );
    else if (!seen404.home)
      here.warns.push(`The 404 page is on the system but offers no way back: no link to the front page and nothing labelled as going back. One way back is the whole job of a 404.`);
  } catch (e) {
    crossWarns.push(`The 404 route could not be opened (${String(e.message ?? e).split("\n")[0]}), so the default-404 gate did not run.`);
  }

  /* ---- the gates that only exist across routes: the furniture has to be literally shared ---- */
  const pages = routes.filter((r) => r.sub && r.header);
  const baseBar = base.header?.desk;
  const norm = (s) => s.toLowerCase().replace(/\s+/g, " ").trim();
  for (const r of pages) {
    const where = routePath(r.target);
    const bar = r.header.desk;
    if (!bar?.found) {
      crossFails.push(
        `${where} has no header the way the front page has one: nothing matching header, nav, banner or navigation, at least 40% of ` +
          `the width, sits across the top of it. Either the route drops the bar, or it draws its own out of plain divs with a narrow ` +
          `nav inside, which is a second header wearing the first one's clothes and carries no banner landmark for anyone using a ` +
          `screen reader. The header is one component, defined once and imported by every route, and it is the same element on ` +
          `every page.`,
      );
      continue;
    }
    if (baseBar?.found) {
      const want = [...new Set(baseBar.links.map(norm))];
      const got = new Set(bar.links.map(norm));
      const kept = want.filter((l) => got.has(l));
      if (want.length && kept.length / want.length < 0.5)
        crossFails.push(
          `${where} carries a different header: it keeps ${kept.length} of the front page's ${want.length} links ` +
            `(front page ${list(baseBar.links, 5)}; this route ${list(bar.links, 5)}). One header, defined once and imported everywhere. ` +
            `A sub-page with a nav of its own is the shape of a generated site: a designed front page with plain pages bolted to it.`,
        );
      if (!bar.wordmark)
        crossFails.push(`${where} has a header with no wordmark on the left. The same mark sits in the same place on every route, and it is the way back to the front page.`);
    }
    for (const [width, at] of [["1440", bar], ["390", r.header.phone]]) {
      if (at?.overlaps?.length)
        crossFails.push(
          `The header's items sit on top of each other on ${where} at ${width}: ${list(at.overlaps, 3)}. The same bar has to lay out on every route at every width, not only on the front page.`,
        );
    }
    if (bar.here && !bar.marked)
      crossWarns.push(`${where} does not mark its own route in the header (no aria-current, no active class, and its link looks exactly like the others). The header is identical on every page and its current route is marked, so the visitor can see where they are.`);
  }

  const pair = (r) => `${r.h1Font ?? "none"} over ${r.bodyFont ?? "none"}`;
  crossFacts.push(`front page type pair: ${pair(base)}`);
  for (const r of pages) {
    const where = routePath(r.target);
    const sameBody = r.bodyFont === base.bodyFont;
    const sameHead = !r.h1Font || !base.h1Font || r.h1Font === base.h1Font;
    if (!sameBody || !sameHead)
      crossFails.push(
        `The type changes on ${where}: ${pair(r)}, against ${pair(base)} on the front page. One type pair, defined once and ` +
          `imported by every route. A sub-page that quietly reverts to the system stack is the failure this gate exists to catch, ` +
          `because it is invisible in the code and obvious on the screen.`,
      );
  }

  if (base.accent && base.accent.hue !== null) {
    crossFacts.push(`front page accent near hue ${base.accent.hue}deg ${base.accent.sample}`);
    for (const r of pages) {
      const where = routePath(r.target);
      const hues = r.accent?.allHues ?? [];
      if (!hues.some((h) => hueGap(h, base.accent.hue) <= 30))
        crossFails.push(
          `The accent disappears on ${where}: nothing on it is anywhere near the front page's hue ${base.accent.hue}deg ` +
            `(${base.accent.sample}). One accent system, defined once and imported everywhere. A route in black, white and the ` +
            `browser's default blue is a route that left the site.`,
        );
    }
  }
}

await browser.close();

const total = routes.reduce((n, r) => n + r.fails.length, 0) + crossFails.length;
const verdict = total ? "FAIL" : "PASS";
const lines = [];
if (!site) {
  lines.push(`ALLUI RENDER CHECK: ${verdict}`);
  for (const f of base.fails) lines.push(`  FAIL ${f}`);
  for (const w of base.warns) lines.push(`  WARN ${w}`);
  lines.push(`  measured: ${base.facts.join("; ")}`);
  lines.push(`  Now look at these yourself, they are the real pixels: ${base.shots.join(" , ")}`);
} else {
  lines.push(`ALLUI RENDER CHECK: ${verdict} (site, ${routes.length} routes)`);
  for (const r of routes) {
    const where = r.is404 ? `${routePath(r.target)} (the 404)` : r.sub ? routePath(r.target) : `${routePath(r.target)} (front page)`;
    lines.push(`  ROUTE ${where}${r.noVisualJob ? " [no visual job: the two visual gates are warnings here]" : ""}`);
    for (const f of r.fails) lines.push(`    FAIL ${f}`);
    for (const w of r.warns) lines.push(`    WARN ${w}`);
    if (r.facts.length) lines.push(`    measured: ${r.facts.join("; ")}`);
  }
  lines.push("  ACROSS THE SITE");
  for (const f of crossFails) lines.push(`    FAIL ${f}`);
  for (const w of crossWarns) lines.push(`    WARN ${w}`);
  if (crossFacts.length) lines.push(`    measured: ${crossFacts.join("; ")}`);
  lines.push(`  Now look at these yourself, they are the real pixels: ${routes.flatMap((r) => r.shots).join(" , ")}`);
}
if (total) lines.push("  Fix every FAIL, rebuild, and run this check again until it passes.");
console.log(lines.join("\n"));
process.exit(total ? 1 : 0);
