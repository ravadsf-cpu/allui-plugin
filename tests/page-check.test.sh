#!/bin/bash
# Runs the page check on small pages with known faults. bash tests/page-check.test.sh
. "$(dirname "$0")/setup.sh"
# the page check's measurements, on small pages served as files, when a browser is there to open them
C="$here/plugins/allui/scripts/check-page.mjs"; V="$T/view"
row() { printf '<section style="display:grid;grid-template-columns:%s;height:600px"><div style="background:%s"></div><div style="padding:40px"><h2>%s</h2></div></section>' "$1" "$2" "$3"; }
page() { mkdir -p "$V/$1"; printf '<!doctype html><html lang="en"><body style="margin:0;font:18px sans-serif"><main><h1>The bakery on Mill Lane</h1>%s</main>%s</body></html>' "$2" "$3" > "$V/$1/index.html"; }
view() { node "$C" "http://127.0.0.1:$PORT/$1/" --out "$T/shots-$2" ${3:-} > "$T/$2.out" 2>&1; }
seen() { cat "$T/$1.out"; }
BIG='<footer style="height:520px"><p style="font-size:90px">Mill Lane</p></footer>'
if command -v node >/dev/null && [ -z "$ALLUI_NO_BROWSER" ]; then
  page drift "$(row '40% 60%' '#123' Ovens)$(row '44% 56%' '#345' Flour)$(row '43% 57%' '#567' Bread)" "$BIG"
  page good "$(row '40% 60%' '#123' Ovens)$(row '40% 60%' '#345' Flour)$(row '62% 38%' '#567' Bread)" "$BIG"
  page strip "$(row '40% 60%' '#123' Ovens)" '<footer style="height:150px"><a href="/a">Bread</a></footer>'
  page crossed "$(row '40% 60%' '#123' Ovens)<section style=\"margin-top:-90px;position:relative;height:500px\"><div style=\"width:70%;height:400px;background:#345\"></div><h2>Flour</h2></section>" "$BIG"
  page none "$(row '40% 60%' '#123' Ovens)" ""
  # a bar that says which section you are in: stuck, following, and with no mark at all
  bar() { printf '<header style="position:fixed;top:0;left:0;right:0;height:60px;background:#fff"><b>Mill Lane</b> <a href="#a" %s>Ovens</a> <a href="#b">Flour</a> <a href="#c">Bread</a></header><section id="a" style="height:1200px">Ovens</section><section id="b" style="height:1200px">Flour</section><section id="c" style="height:1200px">Bread</section>' "$1"; }
  page stuck "$(bar 'aria-current="true"')" "$BIG"; page unmarked "$(bar '')" "$BIG"
  page follows "$(bar 'aria-current="true"')<script>addEventListener('scroll',()=>{const at=[...document.querySelectorAll('section')].filter(s=>s.getBoundingClientRect().top<400).pop();document.querySelectorAll('header a').forEach(a=>a.setAttribute('aria-current',String(at&&a.hash==='#'+at.id)))})</script>" "$BIG"
  # what is behind the words: nothing, a still texture, a living field, and a ground painted by a neighbour
  field() { printf '<canvas id="f" style="position:fixed;inset:0;width:100%%;height:100%%;z-index:-1"></canvas><div style="height:4200px"></div><script>const c=document.getElementById("f"),g=c.getContext("2d");c.width=360;c.height=225;let t=0;function d(){t+=%s;for(let y=0;y<225;y+=3)for(let x=0;x<360;x+=3){g.fillStyle=`rgb(20,${60+60*Math.sin(x/9+t)*Math.cos(y/7-t)|0},${90+50*Math.sin(y/5+t)|0})`;g.fillRect(x,y,3,3)}requestAnimationFrame(d)}d()</script>' "$1"; }
  page plain '<div style="height:4200px"></div>' "$BIG"; page living "$(field 0.08)" "$BIG"; page still "$(field 0)" "$BIG"
  page behind '<section style="position:relative;height:500px"><div style="position:absolute;inset:0;background:#102030"></div><p style="position:relative;color:#f4f4f4;font-size:22px">Painted by a neighbour</p></section><p style="color:#f4f4f4;font-size:22px">Lost on white paper</p>' "$BIG"
  # wrong only at a tablet's width, faint but not unreadable, and four weak giveaways together
  page tablet '<meta name="viewport" content="width=device-width, initial-scale=1"><style>@media (min-width:700px) and (max-width:900px){.w{width:1100px}}</style><div class="w" style="height:900px">Ovens</div><p style="color:#858585;background:#fff">A line that is a little too faint</p><p style="opacity:.4;color:#858585;background:#fff">A step that is not reached yet</p>' "$BIG"
  page cluster '<h2>The baker'"'"'s hours</h2><h4>Rye</h4><p>Trusted by 10,000+ bakers</p><p>Since 2024-03-01, closed 24 Dec</p><ul><li><b>✓</b> Rye</li><li><b>✓</b> Oat</li><li><b>✓</b> Spelt</li></ul><div style="height:900px"></div>' "$BIG"
  PORT=$((20000 + RANDOM % 20000)); python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$V" >/dev/null 2>&1 & SRV=$!; sleep 1
  # three at a time: each one opens a browser
  view drift d1 & p1=$!; view drift d2 --improve & p2=$!; view good g1 & p3=$!; wait $p1 $p2 $p3
  view strip s1 & p1=$!; view strip s2 --improve & p2=$!; view none n1 & p3=$!; wait $p1 $p2 $p3; view crossed x1 & p1=$!; view stuck b1 & p2=$!; view stuck b2 --improve & p3=$!; wait $p1 $p2 $p3
  view follows b3 & p1=$!; view unmarked b4 & p2=$!; wait $p1 $p2
  view plain w1 & p1=$!; view plain w2 --improve & p2=$!; view living w3 & p3=$!; wait $p1 $p2 $p3; view still w4 & p1=$!; view behind w5 & p2=$!; view tablet t1 & p3=$!; wait $p1 $p2 $p3; view cluster c1 & p1=$!; view cluster c2 --improve & p2=$!; view tablet t2 --improve & p3=$!; wait $p1 $p2 $p3
  kill "$SRV"; wait "$SRV" 2>/dev/null
  if seen d1 | grep -q UNAVAILABLE; then echo "skipped: no browser for the page check"; else
    o="$(seen d1)"; has "drift" "$o" "The column line drifts"; has "drift names" "$o" '"Flour" at 634px (44.0%)'
    o="$(seen d2)"; has "drift, improving" "$o" "FAIL The column line drifts"; hasnt "improving, footer" "$o" "footer is"; hasnt "no corner off the line" "$o" "in a cross"
    o="$(seen g1)"; has "measured" "$o" "column lines at 40%, 62%"; has "four boxes at a corner" "$o" 'FAIL Four flat boxes meet in a cross between "Ovens" and "Flour"'; hasnt "one line, one clearly apart" "$o" "column line drifts"; hasnt "big footer" "$o" "footer is"; hasnt "a close" "$o" "no closing moment"
    o="$(seen s1)"; has "small footer" "$o" "The footer is small: 150px"; has "no close" "$o" "no closing moment"; has "tiny, improving" "$(seen s2)" "FAIL The footer is tiny"
    hasnt "a picture that crosses over" "$(seen x1)" "in a cross"
    has "stuck mark" "$(seen b1)" 'FAIL The header marks "Ovens" as the current section all the way down'; has "stuck, improving" "$(seen b2)" 'FAIL The header marks "Ovens"'
    has "opened" "$(seen b3)" "measured"; hasnt "mark that follows" "$(seen b3)" "the mark never moved"; has "opened" "$(seen b4)" "measured"; hasnt "no mark" "$(seen b4)" "the mark never moved"
    o="$(seen w1)"; has "plain colour" "$o" "FAIL The page is mostly plain background"; has "nothing alive" "$o" "FAIL The page goes dead"
    o="$(seen w2)"; has "plain, improving" "$o" "WARN The page is mostly plain background"; hasnt "a design matter, improving" "$o" "FAIL The page is mostly"
    o="$(seen w3)"; has "measured" "$o" "0 of"; hasnt "a living field" "$o" "plain background"; hasnt "alive" "$o" "goes dead"
    o="$(seen w4)"; hasnt "a still texture is not blank" "$o" "plain background"; has "but it is dead" "$o" "FAIL The page goes dead"
    o="$(seen w5)"; has "lost words" "$o" '"Lost on white paper"'; hasnt "ground in a neighbouring layer" "$o" "Painted by a neighbour"
    o="$(seen t1)"; has "wrong at a tablet's width" "$o" "FAIL The page scrolls sideways at 768px"; has "a little too faint" "$o" '"A line that is a little too' ; hasnt "dimmed on purpose" "$o" "A step that is not reached"; has "broken, improving" "$(seen t2)" "FAIL The page scrolls sideways at 768px"
    o="$(seen c1)"; has "a strong giveaway" "$o" "FAIL The browser tab says nothing"; has "weak ones together" "$o" "small giveaways on one page"; has "numbered" "$o" "(4) "
    o="$(seen c2)"; has "giveaways, improving" "$o" "WARN The browser tab says nothing"; hasnt "giveaways, improving" "$o" "FAIL The browser tab"; hasnt "weak ones, improving" "$o" "FAIL 5 small"
    o="$(seen g1)"; has "counted" "$o" "weak giveaway(s)"; hasnt "one weak sign is not a fault" "$(seen w5)" "small giveaways on one page"
    has "no footer" "$(seen n1)" "no footer element"
  fi
fi
finish
