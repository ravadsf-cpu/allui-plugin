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
 * cannot be read against its ground (light and dark). A page for consumers is
 * also checked for: 300 words or fewer, a big visual on the first screen, a
 * hero that answers the pointer, a pinned scroll story whose frames differ, and
 * motion on nearly every screen. A cause page is checked like a b2b one.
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
if (!url) {
  console.log("ALLUI RENDER CHECK: UNAVAILABLE\n  usage: node check-page.mjs <url> [--audience b2b|b2c|cause] [--surface landing|app]");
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
const fails = [];
const warns = [];
const facts = [];
const shots = [];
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

async function open(viewport, extra = {}) {
  const ctx = await browser.newContext({ viewport, ...extra });
  const page = await ctx.newPage();
  const errors = [];
  const bad = [];
  page.on("pageerror", (e) => errors.push(String(e).slice(0, 90)));
  page.on("console", (m) => m.type() === "error" && !/favicon|Failed to load resource/.test(m.text()) && errors.push(m.text().slice(0, 90)));
  page.on("response", (r) => r.status() >= 400 && !/favicon/.test(r.url()) && bad.push(`${r.status()} ${r.url().slice(0, 70)}`));
  await page.goto(url, { waitUntil: "load", timeout: 30000 });
  await page.waitForTimeout(2200);
  return { ctx, page, errors, bad };
}

try {
  /* Phone, light: the layout, the sizes and the words. */
  const phone = await open({ width: 390, height: 844 }, { isMobile: true, hasTouch: true, deviceScaleFactor: 2 });
  const m = await phone.page.evaluate(probe, true);
  await phone.page.screenshot({ path: path.join(out, "phone-top.png") });
  shots.push(path.join(out, "phone-top.png"));
  const h = await phone.page.evaluate(() => document.documentElement.scrollHeight);
  for (const [i, f] of [0.35, 0.7].entries()) {
    await phone.page.evaluate((y) => window.scrollTo(0, y), h * f);
    await phone.page.waitForTimeout(900);
    const p = path.join(out, `phone-${i + 1}.png`);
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
  const desk = await open({ width: 1440, height: 900 });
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
  const wordCap = audience === "b2c" && surface === "landing" ? 300 : null;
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
  if (surface === "landing" && type.bleed && !type.bleed.underType && type.bleed.widthPct >= 95) {
    fail(
      `The first screen's main visual is a band, not the ground: it is ${type.bleed.widthPct}% wide and ` +
        `${type.bleed.heightPct}% tall, and the headline sits outside it entirely. Stacking a headline, then a ` +
        `strip of scene, then some captions covers half the screen by area and still reads as type on a flat page ` +
        `with an effect panel dropped into it, which is the single thing most often called vibe-coded about a hero. ` +
        `Run the scene to all four edges of the first screen and set the headline on top of it at display scale.`,
    );
  } else if (
    surface === "landing" &&
    type.bleed &&
    (!type.bleed.toEdges || type.bleed.heightPct < 70)
  ) {
    warns.push(
      `The hero visual is ${type.bleed.widthPct}% wide and ${type.bleed.heightPct}% tall${type.bleed.toEdges ? "" : " and inset from the edges"}. A scene that is the ground runs to all four edges of the first screen.`,
    );
  }
  if (surface === "landing" && type.h1Size > 0 && type.h1Size < 40) {
    fail(
      `The headline is ${type.h1Size}px at 1440, and a landing page's headline runs from 40px to over 200px. ` +
        `A hero whose type has been shrunk so a visual can be "the biggest thing on the screen" is the failure ` +
        `that rule exists to prevent, not the way to satisfy it: the scene is the ground, and the headline sits ` +
        `on it at display scale. Set the scene full bleed behind and around the type, and put the headline back up.`,
    );
  }
  if (type.small >= 4) {
    fail(
      `The first screen carries ${type.small} separate runs of text under 16px (${type.samples.join("; ")}). ` +
        `That is copy fragmented into little labels, chips, counts and captions dotted around the visual, which is ` +
        `what "say less" produces when it is read as a word count alone. Say less means fewer things to read, each ` +
        `one larger. The first screen holds the headline at display scale, at most one supporting line, and the one ` +
        `action, and nothing else on it is set below 16px.`,
    );
  } else if (type.small === 3) {
    warns.push(
      `Three runs of text under 16px on the first screen (${type.samples.join("; ")}). One more and the hero reads as a visual surrounded by little captions.`,
    );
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
  if (score <= 1)
    fail(
      `There is no page here, only a document: ${d.bigMedia} visuals at any real size, ${d.scene} canvas or video, ${d.paintPct}% of a screen with anything painted behind it, ${d.keyframes} keyframes and ${moved} elements moving on scroll. Headings, body text, rules and form controls on default white is the one outcome these rules exist to prevent, and no layer licenses it. Give the page a visual world: a background or scene from the catalogue behind the first screen, imagery or data at full-bleed scale, a ground chosen on purpose rather than white by omission, an accent used at scale, a display face with a voice, and motion that arrives as the visitor reads. Restraint means one strong idea committed to, never no idea.`,
    );
  else if (score === 2) warns.push(`The page is close to flat (visual world ${score}/5). One more committed idea, a real background or imagery at scale, would carry it.`);

  /* The material count, at every audience. Real pages carry four or more image and video files; the
     page this was written for carried none, and that single number separated it from every site
     anyone calls good. Zero is a FAIL, because it is never a near miss. */
  facts.push(`${d.realMedia} image or video files on the page`);
  if (d.realMedia === 0 && d.scene === 0)
    fail(
      `There is nothing on this page to look at: no image or video file loads anywhere on it, and no canvas or video either. Measured on real pages at this width, every one anyone calls good carries four or more (a personal site 5, forsemus.org 5, linear.app 8, supabase.com 12, resend.com 10) and the flat page this check was written for carried zero. There are two ways to fix it and you need at least one. Ask the user what real material exists, in one short list, and say what each will become on the page: photographs of the place, the people, the work or the thing; a recording or screenshots of anything running; documents, scans or reports they wrote; a dataset; a map; partners who really are partners. Or, where there is genuinely nothing to photograph, take the page's art from the catalogue and run a background, scene, shader, dithered field, 3D piece or image treatment at the size of a screen, re-skinned to the page. This is not a rule about writing less: the good pages above run from 619 to 2258 words.`,
    );
  else if (d.realMedia === 0)
    warns.push(`No image or video file loads on the page: its only visual is ${d.scene} canvas or video element. One real photograph, recording or document from the subject would do more than any effect. Ask the user what exists.`);

  if (audience === "b2c") {
    if (surface === "landing" && hero < 0.3) fail(`Nothing visual fills the first screen (the biggest image, canvas or scene covers ${Math.round(hero * 100)}% of it). A consumer page opens on a signature object or scene filling at least a third of the screen.`);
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
    if (surface === "landing") {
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
  const top = path.join(out, "desktop-top.png");
  const full = path.join(out, "desktop-full.png");
  await desk.page.screenshot({ path: top });
  await desk.page.screenshot({ path: full, fullPage: true });
  shots.unshift(top, full);
  if (d.unreadable.length) fail(`Text that cannot be read against its ground (under 3:1): ${list(d.unreadable)}.`);
  if (d.faint.length) warns.push(`Low contrast (under 4.5:1): ${list(d.faint)}.`);
  const deskErrs = [...desk.errors, ...desk.bad];
  if (deskErrs.length && !fails.some((f) => f.startsWith("The page logs"))) fail(`The page logs errors or failed requests: ${list(deskErrs, 4)}.`);
  await desk.ctx.close();

  /* Dark: the same page again, in case it follows the system theme and breaks. */
  const dark = await open({ width: 1440, height: 900 }, { colorScheme: "dark" });
  const k = await dark.page.evaluate(probe, false);
  const darkTop = path.join(out, "desktop-dark.png");
  await dark.page.screenshot({ path: darkTop });
  shots.push(darkTop);
  if (k.unreadable.length) fail(`In dark mode, text that cannot be read against its ground (under 3:1): ${list(k.unreadable)}.`);
  if (k.overflow > 0) fail(`The page scrolls sideways in dark mode (${k.overflow}px).`);
  await dark.ctx.close();
} catch (e) {
  await browser.close();
  unavailable(`The page could not be opened at ${url}: ${String(e.message ?? e).split("\n")[0]}. Start the built app first, then run this again.`);
}
await browser.close();

const verdict = fails.length ? "FAIL" : "PASS";
const lines = [`ALLUI RENDER CHECK: ${verdict}`];
for (const f of fails) lines.push(`  FAIL ${f}`);
for (const w of warns) lines.push(`  WARN ${w}`);
lines.push(`  measured: ${facts.join("; ")}`);
lines.push(`  Now look at these yourself, they are the real pixels: ${shots.join(" , ")}`);
if (fails.length) lines.push("  Fix every FAIL, rebuild, and run this check again until it passes.");
console.log(lines.join("\n"));
process.exit(fails.length ? 1 : 0);
