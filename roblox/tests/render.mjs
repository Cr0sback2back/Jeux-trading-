// Dessine dans Chromium les écrans décrits par Fake.dump(), pour les regarder sans Roblox Studio.
// C'est une imitation : les polices et quelques arrondis diffèrent du vrai Roblox.
// Usage : node render.mjs <dossier des .json> [taille en plus de la hauteur]
import { readdirSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');

const [dir, scale = '1'] = process.argv.slice(2);

function draw({ root }) {
  const FLEX = { Left: 'flex-start', Center: 'center', Right: 'flex-end', Top: 'flex-start', Bottom: 'flex-end' };
  const LINE = { Automatic: null, Start: 'flex-start', Center: 'center', End: 'flex-end', Stretch: 'stretch' };
  const len = ([s, o]) => (s ? `calc(${s * 100}% + ${o}px)` : `${o}px`);
  const WEIGHT = { Medium: 500, SemiBold: 600, Bold: 700, ExtraBold: 800, Heavy: 800 };
  const problems = [];
  function make(n, parentList, parentAuto) {
    if (!Array.isArray(n.kids)) n.kids = [];
    if (n.c === 'Path2D') {
      const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      svg.setAttribute('viewBox', '0 0 1 1');
      svg.setAttribute('preserveAspectRatio', 'none');
      svg.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;z-index:3;overflow:visible';
      svg.innerHTML = `<polyline fill="none" vector-effect="non-scaling-stroke" stroke="${n.color}" stroke-width="${n.w}" points="${n.pts.map(p => p.join(',')).join(' ')}"/>`;
      return svg;
    }
    if (!n.size) return null;
    const el = document.createElement('div');
    const st = el.style;
    el.dataset.name = n.name;
    st.boxSizing = 'border-box';
    const autoX = /X/.test(n.auto), autoY = /Y/.test(n.auto);
    const [xs, xo, ys, yo] = n.size;
    if (autoX) st.minWidth = len([xs, xo]); else st.width = len([xs, xo]);
    if (autoY) st.minHeight = len([ys, yo]); else st.height = len([ys, yo]);
    if (autoX) st.width = 'max-content';
    const list = n.kids.find(k => k.c === 'UIListLayout');
    if (parentList) {
      st.position = 'relative';
      st.flexShrink = 0;
      if (parentList.line === 'Stretch' && !autoX && !autoY) { st.height = 'auto'; st.minHeight = len([ys, yo]); }
    } else {
      const grows = parentAuto && ((/Y/.test(parentAuto) && !ys) || (/X/.test(parentAuto) && !xs));
      st.position = grows ? 'relative' : 'absolute';
      st.left = len(n.pos.slice(0, 2));
      st.top = len(n.pos.slice(2));
      if (n.anchor[0] || n.anchor[1]) st.transform = `translate(${-n.anchor[0] * 100}%,${-n.anchor[1] * 100}%)`;
    }
    st.zIndex = n.z;
    if (n.bgt < 1) st.background = `color-mix(in srgb, ${n.bg} ${(1 - n.bgt) * 100}%, transparent)`;
    for (const k of n.kids) {
      if (k.c === 'UIPadding') st.padding = k.pad.map(p => p + 'px').join(' ');
      if (k.c === 'UICorner') st.borderRadius = k.r + 'px';
      if (k.c === 'UIStroke') st.boxShadow = `0 0 0 ${k.w}px ${k.stroke}`;
      if (k.c === 'UIScale') { st.transform = `scale(${k.scale})`; st.transformOrigin = '0 0'; }
      if (k.c === 'UISizeConstraint') st.maxWidth = k.max + 'px';
      if (k.c === 'UIGradient' && n.bgt < 1 && !n.text) {
        const white = n.bg.toLowerCase() === '#ffffff';
        const colors = white ? k.stops.map(s => s[1]) : [n.bg, n.bg];
        st.background = `linear-gradient(${90 + k.rot}deg, ${[colors[0], colors[colors.length - 1]].map((c, i) => `color-mix(in srgb, ${c} ${(1 - k.alpha[i]) * 100}%, transparent)`).join(',')})`;
      }
    }
    if (list) {
      const row = list.dir === 'Horizontal';
      st.display = 'flex';
      st.flexDirection = row ? 'row' : 'column';
      st.gap = list.gap + 'px';
      if (list.wraps) st.flexWrap = 'wrap';
      st.justifyContent = FLEX[row ? list.ha : list.va];
      const across = LINE[list.line] || FLEX[row ? list.va : list.ha];
      st.alignItems = across;
      st.alignContent = 'flex-start';
    }
    if (n.scroll) st.overflowY = 'auto', st.overflowX = 'hidden';
    if (n.text) {
      const t = document.createElement('div');
      const html = (n.rich ? n.text : n.text.replace(/&/g, '&amp;').replace(/</g, '&lt;'))
        .replace(/<font ([^>]*)>/g, (_, a) => `<span style="${(/color="([^"]+)"/.exec(a) || [, ''])[1].replace(/^(.+)$/, 'color:$1;')}${(/size="([^"]+)"/.exec(a) || [, ''])[1].replace(/^(.+)$/, 'font-size:$1px')}">`)
        .replace(/<\/font>/g, '</span>');
      t.innerHTML = html;
      t.style.cssText = `width:100%;color:${n.tc};font-size:${n.ts * 0.92}px;line-height:1.2;white-space:${n.wrap ? 'pre-wrap' : 'pre'};overflow-wrap:break-word;text-align:${n.ax.toLowerCase()};font-weight:${WEIGHT[n.weight] || 500};opacity:${1 - n.tt}`;
      t.className = 'text';
      if (!list) { st.display = 'flex'; st.alignItems = { Top: 'flex-start', Center: 'center', Bottom: 'flex-end' }[n.ay]; }
      el.append(t);
    }
    for (const k of [...n.kids].sort((a, b) => (a.order || 0) - (b.order || 0))) {
      const child = make(k, list, n.auto === 'None' ? null : n.auto);
      if (child) el.append(child);
    }
    return el;
  }
  document.body.append(make(root, null, null));
  const w = innerWidth;
  for (const t of document.querySelectorAll('.text')) {
    const r = t.getBoundingClientRect();
    const label = t.textContent.slice(0, 50);
    if (!r.width || t.closest('[data-name=Status]')) continue;
    if (r.right > w + 1 || r.left < -1) problems.push(`hors écran : ${label}`);
    else if (t.scrollWidth > t.parentElement.clientWidth + 2) problems.push(`texte trop large (${t.scrollWidth} pour ${t.parentElement.clientWidth}) : ${label}`);
  }
  return [...new Set(problems)];
}

const browser = await chromium.launch();
let bad = 0;
await Promise.all(readdirSync(dir).filter(f => f.endsWith('.json')).map(async f => {
  const d = JSON.parse(readFileSync(`${dir}/${f}`, 'utf8'));
  const page = await browser.newPage({ viewport: { width: d.w, height: d.h }, deviceScaleFactor: +scale });
  await page.setContent('<!doctype html><style>*{margin:0}body{background:#0b1020;font-family:"Noto Sans",Roboto,Arial,sans-serif;overflow:hidden;position:relative;width:100vw;height:100vh}[data-name=Root]{overflow:hidden}</style><body></body>');
  const problems = await page.evaluate(draw, { root: { c: 'Frame', name: 'Gui', size: [1, 0, 1, 0], pos: [0, 0, 0, 0], anchor: [0, 0], auto: 'None', bg: '#000', bgt: 1, kids: d.root.kids } });
  await page.screenshot({ path: `${dir}/${f.replace('.json', '.png')}` });
  if (problems.length) { bad++; console.log(`${f}\n  ${problems.join('\n  ')}`); }
  await page.close();
}));
await browser.close();
process.exitCode = bad ? 1 : 0;
