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
 * a button; and grounds with something in them. Each screen is photographed twice
 * with nobody touching it: a page fails when most of its screens are blank
 * colour, or when almost nothing on it is alive once the scrolling stops. At
 * every audience it is also checked for being interactive: a first screen that
 * answers the pointer, two or more things a visitor can operate, and at least
 * one place where scrolling changes the page. There is no word limit on a page; a section fails when it
 * is crammed (over 130 words of prose for a screen of its height). The line
 * between two columns has to fall in the same place from section to section, or
 * clearly somewhere else, and the page has to end on a footer of a real size
 * with a closing moment in it or just above it. A page for
 * consumers is also checked for a big visual on the first screen and motion on
 * nearly every screen.
 *
 * Every page is also read for the small giveaways of generated work (tells.mjs): a default tab title, a
 * blank share card, identical icon cards, labels in spaced capitals, emoji for icons, stand-in names,
 * fields without labels, no visible focus, stock accents and the like. A strong one fails by itself. A
 * weak one is a warning, and four different weak ones on one page fail together.
 *
 * With --improve it checks a page that was improved and not rebuilt. Only what
 * is broken fails (sideways scroll, errors, images and fonts that do not load,
 * text nobody can read, a column line that drifts, a tiny footer); everything about the design is a warning, because the
 * design is the user's and stays.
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
import { anchorTells, focusTells, networkTells, stillTells, stockAccent, tellLine, tellProbe } from "./tells.mjs";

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
const improve = args.includes("--improve");
const BROKEN = /scrolls sideways|logs errors|did not load|failed to load|cannot be read|column line drifts|footer is tiny|the mark never moved|cut off|cut into the line above|stretched out of shape|hidden under the fixed bar|some words never appear|jumps while it loads/;
const maxRoutes = Math.max(1, Math.min(24, parseInt(flag("max-routes", "12"), 10) || 12));
if (!url) {
  console.log("ALLUI RENDER CHECK: UNAVAILABLE\n  usage: node check-page.mjs <url> [--audience b2b|b2c|cause] [--surface landing|app] [--site] [--max-routes 12] [--improve]");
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
/* A headless browser draws WebGL on the processor, and a page with a 3D scene then takes minutes to
   measure. On a Mac it can use the graphics chip, which is also what a visitor's browser does. */
const LAUNCH = process.platform === "darwin" ? { args: ["--use-angle=metal", "--enable-gpu"] } : {};
let browser;
try {
  browser = await pw.chromium.launch(LAUNCH);
} catch {
  try {
    browser = await pw.chromium.launch({ ...LAUNCH, channel: "chrome" });
  } catch {
    unavailable("No Chromium or Chrome could be started.");
  }
}

mkdirSync(out, { recursive: true });
let fails = [];
let warns = [];
let facts = [];
let shots = [];
const fail = (m) => (improve && !BROKEN.test(m) ? warns : fails).push(m);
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
    /* Text laid over a picture has that picture for its ground, which no style says. */
    const t = el.getBoundingClientRect();
    const onPicture = [...(el.closest("section, header, footer, main > div") ?? main).querySelectorAll("img, picture")].some((im) => {
      const r = im.getBoundingClientRect();
      return !el.contains(im) && r.left <= t.left + t.width / 2 && r.right >= t.left + t.width / 2 && r.top <= t.top + t.height / 2 && r.bottom >= t.top + t.height / 2;
    });
    if (onPicture) continue;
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
    if (ratio < 3) {
      el.setAttribute("data-allui-low", low.length);
      low.push({ item, name: `"${label(el)}"`, fg });
    } else if (ratio < (large ? 3 : 4.5)) {
      /* a step not reached yet, or a control switched off: faint is what it means */
      let seen = 1;
      for (let x = el; x; x = x.parentElement) seen *= parseFloat(getComputedStyle(x).opacity);
      if (seen < 0.6 || el.closest(":disabled, [aria-disabled=true], [aria-hidden=true]")) continue;
      el.setAttribute("data-allui-faint", soft.length);
      soft.push({ item, name: `"${label(el)}"`, fg, floor: large ? 3 : 4.5 });
    }
  }
  res.unreadable = low;
  res.faint = soft;
  return res;
};

/* A small page of its own that reads screenshots back as pixels, so the check needs nothing installed
   beyond the browser it already has. */
let reader = null;
async function pixels(work, ...shotsIn) {
  if (!reader) {
    reader = await (await browser.newContext()).newPage();
    await reader.setContent("<!doctype html><title>pixels</title>");
    await reader.evaluate(() => {
      window.readShot = async (b64) => {
        const image = new Image();
        image.src = `data:image/png;base64,${b64}`;
        await image.decode();
        const c = document.createElement("canvas");
        c.width = image.naturalWidth;
        c.height = image.naturalHeight;
        const g = c.getContext("2d", { willReadFrequently: true });
        g.drawImage(image, 0, 0);
        return { w: c.width, h: c.height, data: g.getImageData(0, 0, c.width, c.height).data };
      };
    });
  }
  return reader.evaluate(work, shotsIn.map((b) => b.toString("base64")));
}

/* The styles say what is behind a line of text only when its own ancestors paint it. A ground laid in a
   neighbouring layer (a shader, a masked picture, a fixed backdrop) is invisible to them, so every line
   about to be called unreadable is looked at once more: hide the words, photograph what is behind them. */
async function confirmLow(page, low, mark = "low") {
  const real = [];
  for (const [i, { item, name, fg, floor = 3 }] of low.entries()) {
    if (i >= 12) {
      real.push(item);
      continue;
    }
    const el = page.locator(`[data-allui-${mark}="${i}"]`).first();
    try {
      await el.scrollIntoViewIfNeeded({ timeout: 1500 });
      await el.evaluate((e) => {
        for (const x of [e, ...e.querySelectorAll("*")]) {
          x.style.setProperty("transition", "none", "important");
          x.style.setProperty("color", "transparent", "important");
          x.style.setProperty("-webkit-text-fill-color", "transparent", "important");
        }
      });
      await page.waitForTimeout(250);
      const shot = await el.screenshot({ timeout: 3000 });
      const bg = await pixels(async ([b64]) => {
        const { data } = await window.readShot(b64);
        return [0, 1, 2].map((k) => {
          const v = [];
          for (let j = k; j < data.length; j += 4) v.push(data[j]);
          return v.sort((a, b) => a - b)[v.length >> 1];
        });
      }, shot);
      const lum = (c) => c.reduce((t, v, k) => t + [0.2126, 0.7152, 0.0722][k] * ((v /= 255) <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4), 0);
      const a = lum(fg.slice(0, 3).map((v, k) => v * fg[3] + bg[k] * (1 - fg[3]))) + 0.05;
      const b = lum(bg) + 0.05;
      const ratio = Math.max(a, b) / Math.min(a, b);
      if (ratio < floor) real.push(`${name} ${ratio.toFixed(1)}:1`);
    } catch {
      real.push(item);
    }
  }
  return real;
}

/* What a screen is made of and whether it is alive, from two photographs of it 600ms apart with nobody
   touching it. The limits come from pages measured on 27 December 2026: of ten screens,
   allui had 0 mostly blank and 7 alive, Econi 3 and 7, a personal site 5 and 4. Two pages that met every
   other rule here and were still called very low quality had 6 blank and 0 alive, and 1 blank and 2 alive.
   A page drawn from edge to edge can hold still and be loved (antifailure.dev has 1 alive), but no
   measurement tells such a drawing from a cut-out photograph, so this asks every page for some life. */
async function worldOf(page, height) {
  const reach = Math.max(0, height - 900);
  const stops = Math.min(10, Math.max(2, Math.round(reach / 720) + 1));
  const screens = [];
  await page.mouse.move(2, 2);
  for (let i = 0; i < stops; i++) {
    await page.evaluate((v) => window.scrollTo({ top: v, behavior: "instant" }), (reach * i) / (stops - 1));
    await page.waitForTimeout(1300);
    const first = await page.screenshot();
    await page.waitForTimeout(600);
    const second = await page.screenshot();
    const seen = await pixels(async ([a64, b64]) => {
      const a = await window.readShot(a64);
      const b = await window.readShot(b64);
      const T = 24;
      let tiles = 0;
      let blank = 0;
      let changed = 0;
      const tones = new Map();
      for (let ty = 0; ty + T <= a.h; ty += T) {
        for (let tx = 0; tx + T <= a.w; tx += T) {
          const sum = [0, 0, 0];
          const sq = [0, 0, 0];
          let diff = 0;
          for (let y = ty; y < ty + T; y++) {
            for (let x = tx; x < tx + T; x++) {
              const i = (y * a.w + x) * 4;
              let far = 0;
              for (let k = 0; k < 3; k++) {
                const v = a.data[i + k];
                sum[k] += v;
                sq[k] += v * v;
                far = Math.max(far, Math.abs(v - b.data[i + k]));
              }
              if (far > 10) diff++;
            }
          }
          const n = T * T;
          const spread = Math.max(...sum.map((v, k) => Math.sqrt(Math.max(0, sq[k] / n - (v / n) ** 2))));
          tiles++;
          if (spread < 0.8) blank++;
          if (diff / n > 0.02) changed++;
          const tone = sum.map((v) => Math.floor(v / n / 24)).join();
          tones.set(tone, (tones.get(tone) ?? 0) + 1);
        }
      }
      const [r, g, bl] = [...tones].sort((x, y) => y[1] - x[1])[0][0].split(",").map((v) => (Number(v) * 24 + 12) / 255);
      const hi = Math.max(r, g, bl);
      const lo = Math.min(r, g, bl);
      const strong = hi - lo > 0.3 && (hi - lo) / hi > 0.45;
      return { blank: blank / tiles, alive: changed / tiles, strong };
    }, first, second);
    screens.push(seen);
  }
  await page.evaluate(() => window.scrollTo({ top: 0, behavior: "instant" }));
  const share = (test) => screens.filter(test).length / screens.length;
  return {
    screens,
    blank: share((x) => x.blank > 0.7),
    alive: share((x) => x.alive > 0.01),
    strong: share((x) => x.strong),
  };
}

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
    height: Math.round(barRect.height),
  };
};

/* Which section the header says you are in. A one-page site whose bar marks "The parts" at the top, at the
   price and at the footer is telling the visitor something false, so each linked section is brought up in
   turn and the marked link read again. Only an explicit mark counts, never a guess from colour. */
const sectionProbe = async () => {
  const bare = (p) => p.replace(/\/+$/, "");
  const links = [...document.querySelectorAll("header a[href*='#'], nav a[href*='#']")].flatMap((e) => {
    const r = e.getBoundingClientRect();
    if (r.width < 4 || r.height < 4 || r.top + scrollY > 180) return [];
    try {
      const url = new URL(e.getAttribute("href"), location.href);
      const target = url.hash.length > 1 && document.getElementById(decodeURIComponent(url.hash.slice(1)));
      return target && bare(url.pathname) === bare(location.pathname) ? [{ e, target }] : [];
    } catch {
      return [];
    }
  });
  const on = ({ e }) => (e.getAttribute("aria-current") || "false") !== "false" || e.dataset.active === "true";
  const said = [];
  const targets = [...new Set(links.map((l) => l.target))];
  for (const target of targets) {
    scrollTo({ top: target.getBoundingClientRect().top + scrollY - innerHeight * 0.15, behavior: "instant" });
    await new Promise((done) => setTimeout(done, 450));
    said.push(links.filter(on).map(({ e }) => e.innerText.trim().replace(/\s+/g, " ").slice(0, 28)).join(" and "));
  }
  scrollTo({ top: 0, behavior: "instant" });
  return { stops: targets.length, said };
};

/* The lines and the close, run once the page has been scrolled so that nothing is still waiting to arrive.
   A page reads as a stack of template blocks when the line between its two columns lands somewhere
   slightly different in every section: the page this was written for had it at 40%, 44% and 43%. So
   every section's two-column rows are found and the line recorded. A line is hard when the two sides
   meet on it and one of them is a picture or a painted panel, which is when the eye can see it. */
const layoutProbe = () => {
  const vw = innerWidth;
  const shown = (e) => {
    const r = e.getBoundingClientRect();
    const s = getComputedStyle(e);
    return r.width > 4 && r.height > 4 && s.visibility !== "hidden" && s.display !== "none";
  };
  const name = (e) => (e.querySelector("h1, h2, h3")?.innerText || e.innerText || e.tagName).trim().replace(/\s+/g, " ").slice(0, 32);
  const size = (e) => { const r = e.getBoundingClientRect(); return r.width * r.height; };
  const clear = (c) => c === "transparent" || /[,/] ?0\)$/.test(c);
  /* What a column looks like at its edge: a picture that fills it, its own paint, or nothing. */
  const face = (e) => {
    const media = [e, ...e.querySelectorAll("img, video, canvas, svg, iframe, picture")].some((m) => /^(img|video|canvas|svg|iframe|picture)$/i.test(m.tagName) && size(m) > size(e) * 0.7);
    if (media) return "picture";
    for (const k of [e, e.firstElementChild]) {
      if (!k || size(k) < size(e) * 0.85) continue;
      const s = getComputedStyle(k);
      if (s.backgroundImage !== "none") return "picture";
      if (!clear(s.backgroundColor)) return s.backgroundColor;
    }
    return "";
  };
  const blocks = [...document.querySelectorAll("section, main > div, main > article")].filter((e) => shown(e) && !e.closest("header, footer, nav") && e.getBoundingClientRect().height > 200);
  const sections = blocks.filter((e) => !blocks.some((o) => o !== e && e.contains(o)));
  const splits = [];
  sections.forEach((section, at) => {
    const queue = [section];
    while (queue.length) {
      const e = queue.shift();
      const box = e.getBoundingClientRect();
      if (box.width < vw * 0.55 || box.height < 200) continue;
      if (e.closest("table, pre, form, [role=application], [data-demo]")) continue;
      const cols = [...e.children]
        .filter((k) => shown(k) && !["absolute", "fixed"].includes(getComputedStyle(k).position))
        .map((k) => ({ k, r: k.getBoundingClientRect() }))
        .filter((c) => c.r.width >= vw * 0.15 && c.r.height >= 120)
        .sort((a, b) => a.r.left - b.r.left);
      const [a, b] = cols;
      const beside =
        cols.length === 2 &&
        b.r.left >= a.r.right - 4 &&
        Math.min(a.r.bottom, b.r.bottom) - Math.max(a.r.top, b.r.top) > Math.min(a.r.height, b.r.height) * 0.5 &&
        a.r.width + b.r.width > vw * 0.5;
      if (!beside) {
        queue.push(...e.children);
        continue;
      }
      const meet = b.r.left - a.r.right <= vw * 0.01;
      const [one, two] = [face(a.k), face(b.k)];
      const seen = one !== two || one === "picture";
      splits.push({ at, name: name(section), left: Math.round(a.r.right), right: Math.round(b.r.left), top: Math.round(Math.min(a.r.top, b.r.top) + scrollY), bottom: Math.round(Math.min(a.r.bottom, b.r.bottom) + scrollY), hard: meet && seen });
    }
  });

  /* The footer, and the last section above it, which are the page's close. */
  const foot = [...document.querySelectorAll("footer, [role=contentinfo]")].filter((e) => shown(e) && !e.closest("section, article, blockquote, figure")).pop();
  let footer = null;
  const type = (root) => {
    const runs = [];
    const walk = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    while (walk.nextNode()) {
      const text = walk.currentNode.textContent.trim();
      const on = walk.currentNode.parentElement;
      if (text.length < 2 || !on || !shown(on) || on.closest("[aria-hidden=true]")) continue;
      runs.push({ size: parseFloat(getComputedStyle(on).fontSize), chars: text.length });
    }
    return runs;
  };
  const picture = (root) => Math.max(0, ...[...root.querySelectorAll("img, video, canvas, svg, picture")].filter(shown).map(size)) / (vw * innerHeight);
  if (foot) {
    const runs = type(foot);
    const chars = runs.reduce((n, r) => n + r.chars, 0);
    const last = sections.at(-1);
    const biggest = (root) => Math.max(0, ...type(root).map((r) => r.size));
    /* Oversized words set for show are often hidden from screen readers, and still close a page. */
    const showy = [...foot.querySelectorAll("[aria-hidden=true]")].filter(shown).map((e) => parseFloat(getComputedStyle(e).fontSize));
    footer = {
      height: Math.round(foot.getBoundingClientRect().height),
      biggest: Math.round(Math.max(biggest(foot), 0, ...showy)),
      smallPct: chars ? Math.round((runs.filter((r) => r.size < 14).reduce((n, r) => n + r.chars, 0) / chars) * 100) : 0,
      picture: picture(foot),
      before: last ? { biggest: Math.round(biggest(last)), picture: picture(last), name: name(last) } : null,
      short: [...foot.querySelectorAll("a[href], button")].filter((e) => shown(e) && e.getBoundingClientRect().height < 24).map((e) => `${(e.getAttribute("aria-label") || e.innerText || "link").trim().slice(0, 24)} ${Math.round(e.getBoundingClientRect().height)}px`),
    };
  }
  return { splits, footer };
};

/* Two hard lines within a twentieth of the width of each other are one line that was missed. Further
   apart than that they are two decisions, and closer than ten pixels nobody can tell. */
function driftOf(splits, vw = 1440) {
  const near = (a, b) => Math.min(Math.abs(a.left - b.left), Math.abs(a.right - b.right), Math.abs((a.left + a.right - b.left - b.right) / 2));
  const say = (x) => `"${x.name}" at ${Math.round((x.left + x.right) / 2)}px (${(((x.left + x.right) / 2 / vw) * 100).toFixed(1)}%)`;
  const hard = splits.filter((x) => x.hard);
  const off = hard.filter((a) => hard.some((b) => b.at !== a.at && near(a, b) > 10 && near(a, b) <= vw * 0.05));
  /* With a gutter between the columns the line is softer, so only sections that follow each other count. */
  const soft = [];
  const rows = splits.filter((x, i) => splits.findIndex((y) => y.at === x.at) === i);
  for (let i = 1; i < rows.length; i++) {
    const [a, b] = [rows[i - 1], rows[i]];
    if (a.hard && b.hard) continue;
    if (near(a, b) > 16 && near(a, b) <= 40) soft.push(`${say(a)} then ${say(b)}`);
  }
  /* On one line and butted top to bottom, four boxes meet at a point, which is the same stiffness again. */
  const corners = hard.flatMap((a) => hard.filter((b) => b.at > a.at && near(a, b) <= 10 && Math.abs(b.top - a.bottom) <= 4).map((b) => `"${a.name}" and "${b.name}"`));
  return { off: [...new Set(off.map(say))], soft, corners };
}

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

/* The not-found pages that frameworks and hosts serve when nobody made one. */
const DEFAULT_404 = [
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

/* Two things only the server can say: what a wrong address gets, and how much of the page is there before its
   script runs. */
async function serverTells(target) {
  const strong = [];
  const weak = [];
  try {
    const html = await (await fetch(target)).text();
    const body = html.replace(/<(script|style|template|noscript|head)\b[\s\S]*?<\/\1>/gi, " ").replace(/<[^>]+>/g, " ");
    if (body.split(/\s+/).filter((w) => /\w{2}/.test(w)).length < 20)
      weak.push({ id: "script-only", text: "The page is empty until its script runs, so search engines and link previews see nothing. Render the words on the server or at build time.", found: [] });
    const lost = await fetch(new URL(`/allui-no-such-page-${Date.now().toString(36)}`, target));
    const text = await lost.text();
    const hit = DEFAULT_404.slice(0, 4).find(([re]) => re.test(text));
    if (hit) strong.push({ id: "default-404", text: `A wrong address shows ${hit[1]}. Make a not-found page in the site's own look, with a way back.`, found: [] });
  } catch {
    /* the page opened in the browser; these two are extras */
  }
  return { strong, weak };
}

async function open(target, viewport, extra = {}) {
  const ctx = await browser.newContext({ viewport, ...extra });
  const page = await ctx.newPage();
  const errors = [];
  const bad = [];
  const images = [];
  const logs = [];
  await ctx.addInitScript(() => {
    window.__alluiShift = [];
    try {
      new PerformanceObserver((l) => {
        for (const e of l.getEntries()) if (!e.hadRecentInput) window.__alluiShift.push({ by: e.value, what: e.sources?.map((x) => x.node).find((n) => n?.nodeType === 1)?.tagName?.toLowerCase() ?? "" });
      }).observe({ type: "layout-shift", buffered: true });
    } catch {
      /* not measured in this browser */
    }
  });
  page.on("console", (m) => m.type() === "log" && !/\[(HMR|Fast Refresh|vite)\]|React DevTools/i.test(m.text()) && logs.push(m.text()));
  page.on("requestfinished", async (r) => {
    if (r.resourceType() !== "image" || !/^https?:/.test(r.url())) return;
    try {
      images.push({ url: r.url(), bytes: (await r.sizes()).responseBodySize });
    } catch {
      /* the page was closed first */
    }
  });
  page.on("pageerror", (e) => errors.push(String(e).slice(0, 90)));
  page.on("console", (m) => m.type() === "error" && !/favicon|Failed to load resource/.test(m.text()) && errors.push(m.text().slice(0, 90)));
  page.on("response", (r) => r.status() >= 400 && !/favicon/.test(r.url()) && bad.push(`${r.status()} ${r.url().slice(0, 70)}`));
  const response = await page.goto(target, { waitUntil: "load", timeout: 30000 });
  await page.waitForTimeout(2200);
  return { ctx, page, errors, bad, images, logs, headers: response ? response.headers() : {}, status: response ? response.status() : null };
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
  const strong = [];
  const weak = [];
  const tell = (t) => {
    strong.push(...t.strong);
    weak.push(...t.weak);
    if (t.pieces?.length) pieces = t.pieces;
  };
  let pieces = [];
  /* a year is not out of date in its first month */
  const year = new Date(Date.now() - 31 * 864e5).getFullYear();
  const landing = pageSurface === "landing";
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
    tell(await phone.page.evaluate(tellProbe, { phone: true, landing, year }));
    if (landing && headerPhone?.pinned && headerPhone.height > 88) strong.push({ id: "tall-bar", text: `The header stays on screen and is ${headerPhone.height}px tall on a phone. Keep it near 60.`, found: [] });
    /* The widths nobody looks at: small phones, tablets, and the sizes either side of 1440. */
    const spills = [];
    for (const w of [320, 360, 430, 768, 1024, 1280, 1920]) {
      await phone.page.setViewportSize({ width: w, height: 844 });
      await phone.page.waitForTimeout(260);
      const by = await phone.page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      if (by > 3) spills.push({ w, by });
    }
    const wide = spills.filter((x) => x.w !== 320 && m.overflow <= 0);
    if (wide.length) fail(`The page scrolls sideways at ${wide.map((x) => `${x.w}px (${x.by}px too wide)`).join(", ")}. Look at it at those widths too.`);
    else if (spills.length && m.overflow <= 0) weak.push({ id: "w320", text: `The page is ${spills[0].by}px too wide at 320px, the smallest phones and 400% zoom.`, found: [] });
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
    /* No limit on the page: allui's own homepage runs to 1,120 words and reads as light. What reads as
       heavy is a crammed section, so prose is counted for each screen of a section's height. Measured on
       linear.app, vercel.com, supabase.com and allui.app: most sections sit under 80, the fullest good
       ones reach about 125, and the two past that read as walls of text. */
    const perScreen = Math.round(d.words / Math.max(1, H / 900));
    if (pageSurface === "landing") {
      const sections = await desk.page.evaluate(() => {
        const all = [...document.querySelectorAll("section, main > div, main > article")].filter((e) => !e.closest("header, footer, nav") && e.getBoundingClientRect().height > 200);
        return all
          .filter((e) => !all.some((o) => o !== e && e.contains(o)))
          .map((e) => {
            const walk = document.createTreeWalker(e, NodeFilter.SHOW_TEXT);
            let words = 0;
            while (walk.nextNode()) {
              const on = walk.currentNode.parentElement;
              if (!on || on.closest("pre, code, table, form, svg, nav, button, script, style, [data-demo], [aria-hidden=true]")) continue;
              if (typeof on.checkVisibility === "function" && !on.checkVisibility({ visibilityProperty: true })) continue;
              words += walk.currentNode.textContent.trim().split(/\s+/).filter(Boolean).length;
            }
            const height = e.getBoundingClientRect().height;
            const title = (e.querySelector("h1, h2, h3")?.innerText || e.innerText || "").trim().replace(/\s+/g, " ").slice(0, 40);
            return { title, words, dense: Math.round(words / Math.max(1, height / innerHeight)) };
          });
      });
      const crammed = sections.filter((x) => x.dense > 130);
      const full = sections.filter((x) => x.dense > 80 && x.dense <= 130);
      const say = (x) => `"${x.title}" ${x.words} words, ${x.dense} for each screen of its height`;
      if (crammed.length) fail(`Too many words for the room they have: ${list(crammed.map(say), 4)}. A section holds about 80 words of prose for each screen of height. Split it, give it more room, or turn words into something shown.`);
      if (full.length) warns.push(`Sections fuller than the 80 words a screen to aim for: ${list(full.map(say), 4)}.`);
      if (sections.length) facts.push(`${sections.length} sections, the fullest at ${Math.max(...sections.map((x) => x.dense))} words of prose a screen`);
    }
    facts.push(`${d.words} words (${perScreen} a screen)`, `headline "${(d.h1 ?? "").replace(/\s+/g, " ")}" in ${d.h1Font ?? "?"}`, `${H}px tall`);

    /* Two numbers: the biggest picture, and the biggest of anything that shows the product at work, which
       is often live markup (running code, a table, a form, a demo marked data-demo) and not a picture. */
    const heroArea = (selector) => desk.page.evaluate((selector) => {
      const vw = innerWidth;
      const vh = innerHeight;
      let best = 0;
      for (const e of document.querySelectorAll(selector)) {
        const r = e.getBoundingClientRect();
        const w = Math.max(0, Math.min(r.right, vw) - Math.max(r.left, 0));
        const hh = Math.max(0, Math.min(r.bottom, vh) - Math.max(r.top, 0));
        best = Math.max(best, (w * hh) / (vw * vh));
      }
      return best;
    }, selector);
    const PICTURES = "canvas, video, img, svg, iframe, picture";
    const hero = await heroArea(PICTURES);
    const heroWork = await heroArea(`${PICTURES}, pre, table, form, figure, [role=application], [data-demo]`);
    facts.push(`biggest visual fills ${Math.round(hero * 100)}% of the first screen, product at work ${Math.round(heroWork * 100)}%`);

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
        return r.top < vh && r.bottom > 0 && r.left < vw && r.right > 0 && r.width > 0 && r.height > 0;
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
          scene = { film: e.tagName === "VIDEO", left: r.left, right: r.right, top: r.top, bottom: r.bottom, w, h: hh };
        }
      }
      let bleed = null;
      if (scene) {
        const h1r = h1 ? h1.getBoundingClientRect() : null;
        bleed = {
          film: scene.film,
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
        /* Code, a table and a drawing are the product being shown, not labels scattered around it. */
        if (e.closest("pre, code, table, svg")) continue;
        /* Nor is anything nobody can see: a marquee's second copy, a label that waits for a hover. */
        if (e.closest("[aria-hidden=true]")) continue;
        if (typeof e.checkVisibility === "function" && !e.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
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
    if (pageSurface === "landing" && type.bleed && !type.bleed.film && !type.bleed.underType && type.bleed.widthPct >= 95) {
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
      Math.max(hero, heroWork) < 0.18 &&
      (!type.bleed.toEdges || type.bleed.heightPct < 70)
    ) {
      warns.push(
        `The hero visual is ${type.bleed.widthPct}% wide and ${type.bleed.heightPct}% tall${type.bleed.toEdges ? "" : " and inset from the edges"}. The first screen shows the product at work at a real size, or a scene that runs to all four edges.`,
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
        /* On a phone a menu button counts when the desktop bar has the links it folds away. */
        const folded = phoneWidth && bar.toggle && (bar.links.length >= 1 || (headerDesk?.links?.length ?? 0) >= 2);
        const enough = bar.links.length >= 2 || folded;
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
        `There is nothing on this page to look at: no image or video file loads anywhere on it, and no canvas or video either. Measured on real pages at this width, every one anyone calls good carries four or more (a personal site 5, forsemus.org 5, linear.app 8, supabase.com 12, resend.com 10) and the flat page this check was written for carried zero. Use real material from the user, or take the page's art from the catalogue at the size of a screen.`,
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
    if (pageSurface === "landing") {
      const bar = await desk.page.evaluate(sectionProbe);
      if (bar.stops >= 3 && bar.said[0] && new Set(bar.said).size === 1) {
        fail(
          `The header marks "${bar.said[0]}" as the current section all the way down the page: ${bar.stops} linked sections ` +
            `were scrolled to and the mark never moved. Update it from the section in view, or take the mark off.`,
        );
      }
      const { splits, footer } = await desk.page.evaluate(layoutProbe);
      const { off, soft, corners } = driftOf(splits);
      const halves = [...new Set(splits.map((x) => x.at))];
      if (halves.some((v, i) => halves[i + 1] === v + 1 && halves[i + 2] === v + 2))
        weak.push({ id: "halves", text: "Three sections in a row are words on one side and a picture on the other. Lay one of them out another way: full width, a long list, or the picture crossing the join.", found: [] });
      if (splits.length) facts.push(`column lines at ${[...new Set(splits.map((x) => `${Math.round(((x.left + x.right) / 28.8))}%`))].join(", ")}`);
      if (off.length) {
        fail(
          `The column line drifts down the page: ${list(off, 6)}. These are close enough to read as one line that was missed, ` +
            `which is what makes a page feel like stacked template blocks. Choose one line, set it once (a shared grid or a ` +
            `--line variable), and put every one of these sections on it. A section meant to be different moves well away, ` +
            `by a tenth of the width or more.`,
        );
      }
      if (corners.length) {
        fail(
          `Four flat boxes meet in a cross between ${list(corners, 3)}, which reads as template blocks stacked on each other. ` +
            `Lay one of the two out again with the same words and pictures: let its picture cross into the other section, ` +
            `run it full width with the words over a calm part of it, or set the words above a wide picture.`,
        );
      }
      if (soft.length) warns.push(`Columns that nearly line up from one section to the next: ${list(soft, 3)}. Share one line or move them clearly apart.`);
      if (!sub) {
        if (footer) facts.push(`footer ${footer.height}px tall, its largest type ${footer.biggest}px`);
        if (improve) {
          if (footer && footer.height < 200) fail(`The footer is tiny: ${footer.height}px at 1440. Give the words it has a readable size and room around them, in the page's own style.`);
        } else if (!footer) {
          fail("The page has no footer element. End it with one: the mark, the links that matter, how to reach a person, and a last thing worth looking at.");
        } else {
          if (footer.height < 400) {
            fail(
              `The footer is small: ${footer.height}px tall at 1440, ${Math.round(footer.height / 9)}% of a screen. Good sites give theirs half a ` +
                `screen or more (Linear 467px, Resend 636px, Stripe 1299px). Make it a place: the page's motif or its name at full ` +
                `size, the links at 16px in real columns, and the one fact a visitor scrolls down for. Bigger content, not padding.`,
            );
          }
          const closes = [footer, footer.before].some((x) => x && (x.biggest >= 40 || x.picture >= 0.25));
          if (!closes) fail(`The page has no closing moment: in the footer and the section above it nothing is set above ${Math.max(footer.biggest, footer.before?.biggest ?? 0)}px and no picture fills a quarter of the screen. Bring the motif back, resolved, at the size of the opening.`);
          if (footer.smallPct > 50) warns.push(`Most of the footer (${footer.smallPct}% of its words) is set under 14px.`);
          if (footer.short.length) warns.push(`Footer links under 24px tall at 1440: ${list(footer.short, 3)}.`);
        }
      }
    }
    let ground = null;
    if (pageSurface === "landing" && !sub) {
      ground = await worldOf(desk.page, H);
      const n = ground.screens.length;
      const of = (share) => `${Math.round(share * n)} of ${n}`;
      facts.push(
        `${of(ground.blank)} screens mostly blank colour (${ground.screens.map((x) => `${Math.round(x.blank * 100)}%`).join(" ")})`,
        `${of(ground.alive)} screens alive with nobody touching the page`,
      );
      const plain = ground.screens.map((x, i) => (x.blank > 0.7 ? i + 1 : 0)).filter(Boolean).join(", ");
      const cure =
        `Give those sections a ground with depth in it (footage, a shader, smoke or liquid, a tiled floor, contours, a map, the subject's own ` +
        `material at the size of the screen), a large thing on it, and something that reads or measures that thing. Fetch three BACKGROUND ` +
        `CANDIDATES from different families and choose from screenshots behind the real headline.`;
      if (ground.blank > 0.5)
        fail(`The page is mostly plain background: ${of(ground.blank)} screens are over 70% flat colour with nothing in it (screens ${plain}, top to bottom). A good object alone on a plain colour is still a plain page. ${cure}`);
      else if (ground.blank > 0.25) warns.push(`${of(ground.blank)} screens are over 70% flat colour (screens ${plain}). ${cure}`);
      const still = ground.screens.map((x, i) => (x.alive > 0.01 ? 0 : i + 1)).filter(Boolean).join(", ");
      const live =
        `Let the ground or the thing itself keep moving slowly on more of them: film that plays, smoke that turns, light crossing a surface, a globe ` +
        `rotating, a demo working through its task. Never the words, never a pulse or a bounce, resting off screen and under reduced motion.`;
      if (ground.alive < 0.25)
        fail(`The page goes dead when the scrolling stops: ${of(ground.alive)} screens change at all with nobody touching them (still: ${still}). Pictures that only slide past on scroll are a slide show. ${live}`);
      else if (ground.alive < 0.4) warns.push(`${of(ground.alive)} screens are alive with nobody touching them. ${live}`);
    }
    const shift = await desk.page.evaluate(() => window.__alluiShift ?? []);
    const jumped = shift.reduce((n, x) => n + x.by, 0);
    if (jumped > 0.25) fail(`The page jumps while it loads (layout shift ${jumped.toFixed(2)}, and 0.1 is the most a good page has): ${list([...new Set(shift.map((x) => x.what).filter(Boolean))], 4)}. Give pictures, films and late parts their size from the start, and fonts a fallback of the same width.`);
    tell(await desk.page.evaluate(tellProbe, { phone: false, landing, year }));
    if (landing && !site) tell(await serverTells(target));
    tell(networkTells({ images: desk.images, headers: desk.headers, logs: desk.logs }));
    if (!sub) {
      strong.push(...(await desk.page.evaluate(anchorTells)));
      strong.push(...(await focusTells(desk.page)));
      await desk.page.evaluate(() => window.scrollTo(0, 0));
    }
    const accent = await desk.page.evaluate(accentProbe);
    const stock = stockAccent(accent.sample);
    if (stock) (stock.strong ? strong : weak).push(stock);
    /* A page whose own ground is a strong colour has already spent its accent on the largest thing there is. */
    const colourGround = (ground?.strong ?? 0) >= 0.45;
    facts.push(
      accent.hue === null
        ? "no accent colour anywhere on the page"
        : `accent near hue ${accent.hue}deg ${accent.sample} in ${accent.jobs.length} job(s): ${accent.jobs.join(", ")}`,
    );
    if (pageSurface === "landing" && accent.jobs.length < (colourGround ? 2 : 3)) {
      fail(
        `The page's accent does ${accent.jobs.length === 0 ? "no job at all" : `only ${accent.jobs.length} job(s)`}` +
          `${accent.hue === null ? "" : ` (${accent.sample}: ${accent.where.join(", ")})`}. That is a colour, not an identity, ` +
          `and it is what a page looks like when it kept the default theme of whatever it was built with. Pick one accent from ` +
          `the subject and spend it in at least four different jobs down the page, so a reader could name the page's colour from ` +
          `memory: the logo mark itself; one full-saturation panel, the only one on the page, which is where the eye goes; an ` +
          `underline or highlight behind the single phrase that matters; ticks, rules and progress marks that draw as something ` +
          `succeeds; the fill of one button. Jobs are counted, not occurrences, so the ` +
          `same colour on twelve identical buttons is still one job. Pair it with exactly one contrast or failure hue if the ` +
          `subject needs one, and never a third.`,
      );
    } else if (pageSurface === "landing" && !colourGround && accent.jobs.length === 3) {
      warns.push(
        `The accent does three jobs (${accent.jobs.join(", ")}). The bar is four, so one more, one full-saturation panel, a ` +
          `highlight behind the phrase that matters or the mark itself, would make it the page's colour rather than a detail in it.`,
      );
    }

    /* Interactive, at every audience: the pointer is answered, there are things to operate, and
       scrolling does more than move the page up. */
    if (!sub) {
      await desk.page.evaluate(() => window.scrollTo(0, 0));
      await desk.page.waitForTimeout(500);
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
      if (pointerFrames < 2) fail("The first screen does not answer the pointer: three pointer positions gave the same picture. The product, the signature object or the hero must react to the mouse.");

      /* Things to operate, counted as things and not as controls: five tabs are one switcher, and a
         form is one form. Links, menus and a film's pause button are not the page's interactivity. */
      const operable = await desk.page.evaluate(() => {
        const things = new Map();
        const controls = 'button, input:not([type=hidden]), select, textarea, summary, [role=tab], [role=slider], [role=switch], [role=button], [role=application], [role=option], [draggable=true], [contenteditable=true], [data-demo], [tabindex="0"]';
        const dragged = [...document.querySelectorAll("body *")].filter((e) => /grab|ew-resize|col-resize|ns-resize|row-resize/.test(getComputedStyle(e).cursor) || (e.tagName === "CANVAS" && getComputedStyle(e).touchAction === "none"));
        for (const e of [...document.querySelectorAll(controls), ...dragged]) {
          if (e.closest("header, footer, nav, a, [aria-hidden=true]")) continue;
          const r = e.getBoundingClientRect();
          if (!r.width || !r.height) continue;
          const name = (e.getAttribute("aria-label") || e.innerText || e.getAttribute("name") || e.tagName).trim().replace(/\s+/g, " ").slice(0, 28);
          if (/^(pause|play|mute|unmute)\b/i.test(name)) continue;
          const thing = e.closest("[data-demo], form, [role=tablist], [role=radiogroup], [role=listbox], [role=application], fieldset, details") || (e.matches("button, [role=button]") ? e.parentElement : e);
          if ([...things.keys()].some((t) => t !== thing && (t.contains(thing) && t.matches("[data-demo], form, [role=application]")))) continue;
          if (!things.has(thing)) things.set(thing, name);
        }
        return [...things.values()];
      });
      facts.push(`${operable.length} thing(s) to operate${operable.length ? ` (${list(operable, 5)})` : ""}`);
      if (operable.length < 2)
        fail(
          `Only ${operable.length} thing(s) on the page can be operated${operable.length ? `: ${list(operable, 3)}` : ""}. A page is never allowed to lack interactivity. Have two or more, each doing what the subject really does and showing a real result: drag, scrub, type and see, compare, step through, sort. A dial or a tab added only to be counted is worse than none. Mark a live demo made of ordinary elements with data-demo so it is counted.`,
        );

      if (pageSurface === "landing") {
        const stories = await desk.page.evaluate(() => [...document.querySelectorAll("*")].filter((e) => getComputedStyle(e).position === "sticky" && e.parentElement && e.parentElement.getBoundingClientRect().height > innerHeight * 1.8 && e.getBoundingClientRect().height > innerHeight * 0.5).map((e) => { const r = e.parentElement.getBoundingClientRect(); return { top: Math.round(r.top + scrollY), height: Math.round(r.height) }; }));
        let best = 0;
        for (const story of stories.slice(0, 2)) {
          const seen = new Set();
          for (let k = 0; k <= 6; k++) {
            await desk.page.evaluate((y) => window.scrollTo(0, y), story.top + (story.height - 900) * (k / 6));
            await desk.page.waitForTimeout(450);
            seen.add(hash(await desk.page.screenshot()));
          }
          best = Math.max(best, seen.size);
          if (best >= 4) break;
        }
        if (stories.length) facts.push(`pinned story shows ${best} of 7 different frames`);
        /* The other way: something large whose shape or place follows the scroll. It has to change when the
           page moves a little and change back when the page moves back, which a one-time fade does not and
           an animation running on its own does not. */
        let driven = null;
        if (best < 4) {
          const sample = () =>
            desk.page.evaluate(() => {
              const got = {};
              [...document.querySelectorAll("body *")].forEach((e, i) => {
                if (e.closest("header, nav")) return;
                const r = e.getBoundingClientRect();
                const shape = e instanceof SVGElement;
                if (r.bottom < 0 || r.top > innerHeight || (!shape && (r.width < 200 || r.height < 100))) return;
                const st = getComputedStyle(e);
                const key = [st.transform, st.translate, st.scale, st.rotate, st.clipPath, st.strokeDashoffset, st.getPropertyValue("--p"), e.scrollLeft].join("|");
                got[i] = { key, name: (e.closest("section")?.querySelector("h2, h3")?.innerText || e.tagName).slice(0, 36) };
              });
              return got;
            });
          for (let y = 300; y < H - 900 && !driven; y += 600) {
            const at = [];
            for (const to of [y, y + 140, y]) {
              await desk.page.evaluate((v) => window.scrollTo({ top: v, behavior: "instant" }), to);
              await desk.page.waitForTimeout(at.length ? 350 : 700);
              at.push(await sample());
            }
            const hit = Object.keys(at[0]).find((i) => at[1][i] && at[2][i] && at[0][i].key !== at[1][i].key && at[0][i].key === at[2][i].key);
            if (hit) driven = at[0][hit].name;
          }
          if (driven) facts.push(`scroll drives something near "${driven}"`);
        }
        if (best < 4 && !driven)
          fail(
            `Scrolling changes nothing on this page${stories.length ? ` (the pinned stage shows ${best} different frames across its length)` : ""}, and that is mandatory. Build a pinned scroll story (a sticky stage inside a section at least twice the screen tall, its artifact changing through three to five states), or have scroll draw, build, turn or carry something large, forwards and back. A fade that plays once does not count.`,
          );
      }
      await desk.page.evaluate(() => window.scrollTo(0, 0));
      await desk.page.waitForTimeout(400);
    }

    if (audience === "b2c" && !sub) {
      if (pageSurface === "landing" && Math.max(hero, heroWork) < 0.18) fail(`Nothing fills the first screen (the biggest picture, scene or piece of the product covers ${Math.round(Math.max(hero, heroWork) * 100)}% of it). A consumer page opens on the product running, live or on film, or on a signature object or scene, at about a third of the screen or more. Mark a live demo made of ordinary elements with data-demo so it is counted.`);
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
    if (d.unreadable.length) d.unreadable = await confirmLow(desk.page, d.unreadable);
    if (d.unreadable.length) fail(`Text that cannot be read against its ground (under 3:1): ${list(d.unreadable)}.`);
    if (d.faint.length) d.faint = await confirmLow(desk.page, d.faint, "faint");
    if (d.faint.length) fail(`Text too faint to read with ease (under 4.5:1, or 3:1 for large type): ${list(d.faint)}.`);
    const deskErrs = [...desk.errors, ...desk.bad];
    if (deskErrs.length && !fails.some((f) => f.startsWith("The page logs"))) fail(`The page logs errors or failed requests: ${list(deskErrs, 4)}.`);
    await desk.ctx.close();

    /* Dark: the same page again, in case it follows the system theme and breaks. */
    const dark = await open(target, { width: 1440, height: 900 }, { colorScheme: "dark" });
    const k = await dark.page.evaluate(probe, false);
    const darkTop = path.join(out, `${prefix}desktop-dark.png`);
    await dark.page.screenshot({ path: darkTop });
    shots.push(darkTop);
    if (k.unreadable.length) k.unreadable = await confirmLow(dark.page, k.unreadable);
    if (k.unreadable.length) fail(`In dark mode, text that cannot be read against its ground (under 3:1): ${list(k.unreadable)}.`);
    if (k.overflow > 0) fail(`The page scrolls sideways in dark mode (${k.overflow}px).`);
    await dark.ctx.close();

    /* Less motion, asked for by the computer: everything shows and nothing loops. */
    if (!sub) {
      const calm = await open(target, { width: 1440, height: 900 }, { reducedMotion: "reduce" });
      const tall = await calm.page.evaluate(() => document.documentElement.scrollHeight);
      for (let y = 0; y < tall; y += 800) {
        await calm.page.evaluate((v) => window.scrollTo(0, v), y);
        await calm.page.waitForTimeout(120);
      }
      await calm.page.waitForTimeout(500);
      strong.push(...(await calm.page.evaluate(stillTells)));
      await calm.ctx.close();
    }
    /* seen at both widths is one thing to fix */
    const once = new Map();
    for (const t of strong) {
      const id = t.id.replace("-phone", "");
      once.set(id, once.has(id) ? { ...once.get(id), found: [...new Set([...once.get(id).found, ...(t.found ?? [])])] } : { ...t, found: t.found ?? [] });
    }
    for (const t of once.values()) fail(tellLine(t));
    /* One or two weak ones are ordinary. Four different kinds are a page nobody looked at closely. */
    const kinds = [...new Map(weak.map((t) => [t.id.replace("-phone", ""), t])).values()];
    if (kinds.length >= 4) fail(`${kinds.length} small giveaways on one page, which together read as generated work. Fix them until three or fewer are left: ${kinds.map((t, i) => `(${i + 1}) ${tellLine(t)}`).join(" ")}`);
    else for (const t of kinds) warns.push(tellLine(t));
    facts.push(`${once.size} strong and ${kinds.length} weak giveaway(s)${pieces.length ? `, style not judged inside ${pieces.join(", ")}` : ""}`);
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
    const hit = DEFAULT_404.find(([re]) => re.test(html) || re.test(seen404.text) || re.test(seen404.title));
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
