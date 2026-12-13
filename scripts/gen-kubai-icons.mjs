#!/usr/bin/env node
/**
 * Extracts authentic Kubai line icon SVG paths from `kubai-icons` and writes
 * `Eave/UI/Icons/KubaiIconsGenerated.swift`.
 *
 * Usage:
 *   node scripts/gen-kubai-icons.mjs
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "..");

const candidatePkgDirs = [
  process.env.KUBAI_ICONS_DIR,
  path.join(repoRoot, "node_modules/kubai-icons"),
  path.join(repoRoot, "../mergeX/node_modules/kubai-icons"),
  path.join(repoRoot, "../gaze/node_modules/kubai-icons"),
  path.join(repoRoot, "../quiet/node_modules/kubai-icons"),
].filter(Boolean);

const pkgDir = candidatePkgDirs.find((dir) =>
  fs.existsSync(path.join(dir, "dist/line/icons"))
);

if (!pkgDir) {
  console.error("Could not find kubai-icons package. Set KUBAI_ICONS_DIR.");
  process.exit(1);
}

const runtimeMod = await import(
  pathToFileURL(path.join(pkgDir, "dist/runtime.js")).href
);
const { lineIconMarkup } = runtimeMod;

// Swift enum case name -> kubai-icons/line/icons/<slug>
const ICON_MAP = {
  // Navigation & Settings Tabs
  settings: "settings",
  panelTop: "panel-top-open",
  panelBottom: "panel-bottom",
  laptop: "laptop",
  command: "command",
  appWindow: "app-window-mac",

  // Appearance
  contrast: "contrast",
  sun: "sun",
  moon: "moon",

  // Menu Bar & Visibility
  eye: "eye",
  eyeOff: "eye-off",
  arrowLeftRight: "arrow-left-right",
  arrowRightToLine: "arrow-right-to-line",
  circleEllipsis: "circle-ellipsis",
  circleOff: "circle-off",

  // Search, Actions & Navigation
  search: "search",
  plus: "plus",
  x: "x",
  circleX: "circle-x",
  check: "check",
  circleCheck: "circle-check",
  circle: "circle",
  chevronRight: "chevron-right",
  arrowRight: "arrow-right",
  arrowUpRight: "arrow-up-right",
  copy: "copy",
  rotateCcw: "rotate-ccw",
  rotateCw: "rotate-cw",
  circleArrowDown: "circle-arrow-down",

  // Notifications, Privacy & Status
  bell: "bell",
  bellDot: "bell-dot",
  bellOff: "bell-off",
  sparkle: "sparkle",
  info: "info",
  shieldCheck: "shield-check",
  shieldLock: "shield-lock",
  hand: "hand",
  triangleAlert: "triangle-alert",
  circleAlert: "circle-alert",
  layoutGrid: "layout-grid",
  cursor: "cursor",

  // Demo / Preview Icons (Settings & Onboarding)
  messageCircle: "message-circle",
  cloud: "cloud",
  globe: "globe",
  terminal: "terminal",
  wifi: "wifi",
  battery: "battery",
};

function parseElementsFromMarkup(markup) {
  const paths = [];
  const pathRegex = /<path\s+([^>]+?)\/>/g;
  let match;
  while ((match = pathRegex.exec(markup)) !== null) {
    const attrs = match[1];
    const dMatch = attrs.match(/\bd="([^"]+)"/);
    if (!dMatch) continue;
    const fillMatch = attrs.match(/\bfill="([^"]+)"/);
    const strokeMatch = attrs.match(/\bstroke="([^"]+)"/);
    const filled = Boolean(fillMatch && fillMatch[1] !== "none");
    const stroked = !strokeMatch || strokeMatch[1] !== "none";
    paths.push({ d: dMatch[1], filled, stroked });
  }

  const circleRegex = /<circle\s+([^>]+?)\/>/g;
  while ((match = circleRegex.exec(markup)) !== null) {
    const attrs = match[1];
    const cx = Number(attrs.match(/\bcx="([^"]+)"/)?.[1] ?? 0);
    const cy = Number(attrs.match(/\bcy="([^"]+)"/)?.[1] ?? 0);
    const r = Number(attrs.match(/\br="([^"]+)"/)?.[1] ?? 0);
    if (r <= 0) continue;
    const fillMatch = attrs.match(/\bfill="([^"]+)"/);
    const strokeMatch = attrs.match(/\bstroke="([^"]+)"/);
    const filled = Boolean(fillMatch && fillMatch[1] !== "none");
    const stroked = !strokeMatch || strokeMatch[1] !== "none";
    const d = `M${cx - r} ${cy}A${r} ${r} 0 1 0 ${cx + r} ${cy}A${r} ${r} 0 1 0 ${cx - r} ${cy}Z`;
    paths.push({ d, filled, stroked });
  }

  const rectRegex = /<rect\s+([^>]+?)\/>/g;
  while ((match = rectRegex.exec(markup)) !== null) {
    const attrs = match[1];
    const x = Number(attrs.match(/\bx="([^"]+)"/)?.[1] ?? 0);
    const y = Number(attrs.match(/\by="([^"]+)"/)?.[1] ?? 0);
    const w = Number(attrs.match(/\bwidth="([^"]+)"/)?.[1] ?? 0);
    const h = Number(attrs.match(/\bheight="([^"]+)"/)?.[1] ?? 0);
    const rx = Math.min(Number(attrs.match(/\brx="([^"]+)"/)?.[1] ?? 0), w / 2, h / 2);
    if (w <= 0 || h <= 0) continue;
    const fillMatch = attrs.match(/\bfill="([^"]+)"/);
    const strokeMatch = attrs.match(/\bstroke="([^"]+)"/);
    const filled = Boolean(fillMatch && fillMatch[1] !== "none");
    const stroked = !strokeMatch || strokeMatch[1] !== "none";
    const d =
      rx > 0
        ? `M${x + rx} ${y}H${x + w - rx}A${rx} ${rx} 0 0 1 ${x + w} ${y + rx}V${y + h - rx}A${rx} ${rx} 0 0 1 ${x + w - rx} ${y + h}H${x + rx}A${rx} ${rx} 0 0 1 ${x} ${y + h - rx}V${y + rx}A${rx} ${rx} 0 0 1 ${x + rx} ${y}Z`
        : `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
    paths.push({ d, filled, stroked });
  }

  const lineRegex = /<line\s+([^>]+?)\/>/g;
  while ((match = lineRegex.exec(markup)) !== null) {
    const attrs = match[1];
    const x1 = Number(attrs.match(/\bx1="([^"]+)"/)?.[1] ?? 0);
    const y1 = Number(attrs.match(/\by1="([^"]+)"/)?.[1] ?? 0);
    const x2 = Number(attrs.match(/\bx2="([^"]+)"/)?.[1] ?? 0);
    const y2 = Number(attrs.match(/\by2="([^"]+)"/)?.[1] ?? 0);
    paths.push({ d: `M${x1} ${y1}L${x2} ${y2}`, filled: false, stroked: true });
  }

  return paths;
}

const entries = [];
for (const [caseName, slug] of Object.entries(ICON_MAP)) {
  const iconFile = path.join(pkgDir, "dist/line/icons", `${slug}.js`);
  if (!fs.existsSync(iconFile)) {
    throw new Error(`Missing kubai-icons line icon: ${slug}`);
  }
  const mod = await import(pathToFileURL(iconFile).href);
  const markup = lineIconMarkup(mod.default, { size: 24, strokeWidth: 1.75 });
  const paths = parseElementsFromMarkup(markup);
  if (paths.length === 0) {
    throw new Error(`No drawable SVG elements parsed for ${slug}: ${markup}`);
  }
  entries.push({ caseName, slug, paths });
}

const outPath = path.join(repoRoot, "Eave/UI/Icons/KubaiIconsGenerated.swift");
fs.mkdirSync(path.dirname(outPath), { recursive: true });

const lines = [
  "// Auto-generated by scripts/gen-kubai-icons.mjs from kubai-icons (line style).",
  "// Do not edit manually.",
  "",
  "import Foundation",
  "",
  "enum KubaiIconName: String, CaseIterable, Sendable, Hashable {",
  ...entries.map((e) => `    case ${e.caseName} = "${e.slug}"`),
  "}",
  "",
  "struct KubaiSVGPrimitive: Sendable {",
  "    let pathData: String",
  "    let isStroked: Bool",
  "    let isFilled: Bool",
  "}",
  "",
  "extension KubaiIconName {",
  "    var primitives: [KubaiSVGPrimitive] {",
  "        switch self {",
];

for (const entry of entries) {
  lines.push(`        case .${entry.caseName}:`);
  lines.push("            return [");
  for (const p of entry.paths) {
    const escaped = p.d.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
    lines.push(
      `                KubaiSVGPrimitive(pathData: "${escaped}", isStroked: ${p.stroked}, isFilled: ${p.filled}),`
    );
  }
  lines.push("            ]");
}

lines.push("        }");
lines.push("    }");
lines.push("}");
lines.push("");

fs.writeFileSync(outPath, lines.join("\n"), "utf8");
console.log(`Generated ${entries.length} Kubai icons -> ${outPath}`);
