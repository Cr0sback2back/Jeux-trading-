// Convertit les textes du site (site/content.js) en module Luau : src/shared/Content.luau
// Usage : node roblox/tools/generate_content.mjs
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const ctx = { window: {} };
vm.createContext(ctx);
vm.runInContext(
  fs.readFileSync(path.join(here, "../../site/content.js"), "utf8").replace("window.CONTENT = {};", "window.CONTENT = {}; var CONTENT = window.CONTENT;"),
  ctx,
);
const C = ctx.window.CONTENT;

const COLORS = { up: "#22c55e", down: "#f43f5e", term: "#22d3ee" };
// HTML des leçons -> RichText de Roblox
function rich(html) {
  const stack = [];
  return html.replace(/<(\/?)(\w+)([^>]*)>/g, (m, close, tag, attrs) => {
    if (close) return stack.pop() ?? "";
    let open = "", end = "";
    if (tag === "b") {
      const c = /class="(up|down)"/.exec(attrs);
      open = c ? `<b><font color="${COLORS[c[1]]}">` : "<b>";
      end = c ? "</font></b>" : "</b>";
    } else if (tag === "span" && attrs.includes("data-term")) {
      open = `<font color="${COLORS.term}"><u>`;
      end = "</u></font>";
    } else throw new Error("Balise non prévue : " + m);
    stack.push(end);
    return open;
  }).replace(/\s+/g, " ").trim();
}
function blocks(html) {
  const out = [];
  let ol = 0;
  for (const m of html.matchAll(/<(ol|ul)>|<(p|li)>([\s\S]*?)<\/\2>/g)) {
    if (m[1]) { ol = m[1] === "ol" ? 1 : 0; continue; }
    out.push({ kind: m[2], bullet: m[2] === "li" ? (ol ? `${ol++}.` : "•") : "", text: rich(m[3]) });
  }
  return out;
}
const terms = (html) => [...new Set([...html.matchAll(/data-term="([^"]+)"/g)].map((m) => m[1]))];

const data = {
  descriptions: C.descriptions,
  lessons: C.lessons.map((l) => ({ id: l.id, icon: l.icon, title: l.title, blocks: blocks(l.body), terms: terms(l.body), key: rich(l.key) })),
  glossary: C.glossary,
  quiz: C.quiz.map((q) => ({ q: q.q, a: q.a, c: q.c + 1, e: q.e })), // index à partir de 1 en Luau
  tips: C.tips,
  tags: C.tags,
  events: C.events,
  eventHelp: C.eventHelp,
};
for (const l of data.lessons) for (const t of l.terms) if (!C.glossary[t]) throw new Error("Mot absent du lexique : " + t);

const str = (s) => '"' + s.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
function lua(v, ind = "") {
  const n = ind + "\t";
  if (Array.isArray(v)) return v.length ? `{\n${v.map((x) => n + lua(x, n) + ",\n").join("")}${ind}}` : "{}";
  if (v && typeof v === "object") return `{\n${Object.entries(v).map(([k, x]) => `${n}[${str(k)}] = ${lua(x, n)},\n`).join("")}${ind}}`;
  if (typeof v === "string") return str(v);
  return String(v);
}
fs.writeFileSync(path.join(here, "../src/shared/Content.luau"),
  "-- Fichier généré par roblox/tools/generate_content.mjs à partir de site/content.js : ne pas modifier à la main.\nreturn " + lua(data).replaceAll("🪙", "🔶").replaceAll("parier à la baisse", "jouer à la baisse").replaceAll("Parier à la baisse", "Jouer à la baisse").replaceAll("Quand un pari (comme", "Quand une position (comme") + "\n"); // Roblox n'affiche pas 🪙 et interdit les paris
console.log(`${data.lessons.length} leçons, ${data.quiz.length} questions, ${Object.keys(data.glossary).length} mots`);
