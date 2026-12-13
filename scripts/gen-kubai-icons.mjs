#!/usr/bin/env node
/**
 * Extracts authentic Kubai line icon SVG paths from `kubai-icons` and writes
 * `Eave/UI/Icons/KubaiIconsGenerated.swift`.
 *
 * Handles:
 * - `<defs><mask>...</mask></defs>` knockout cutouts (e.g. eye-off, circle-off, copy, bell-off)
 * - `opacity="0"` animation-only helper groups (skipped in static icons)
 * - `transform="translate(12 12) scale(S) translate(-12 -12)"` (e.g. circle-arrow-down)
 * - Accurate SVG default `stroke="none"` for fill-only primitives (e.g. dots in circle-ellipsis, info, wifi)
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

const BASE_STROKE_WIDTH = 1.75;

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

function getAttr(attrs, name) {
  const m = attrs.match(new RegExp(`\\b${name}="([^"]+)"`));
  return m ? m[1] : null;
}

function shapeToPathData(tag, attrs) {
  if (tag === "path") {
    return getAttr(attrs, "d");
  }
  if (tag === "circle") {
    const cx = Number(getAttr(attrs, "cx") ?? 0);
    const cy = Number(getAttr(attrs, "cy") ?? 0);
    const r = Number(getAttr(attrs, "r") ?? 0);
    if (r <= 0) return null;
    return `M${cx - r} ${cy}A${r} ${r} 0 1 0 ${cx + r} ${cy}A${r} ${r} 0 1 0 ${cx - r} ${cy}Z`;
  }
  if (tag === "rect") {
    const x = Number(getAttr(attrs, "x") ?? 0);
    const y = Number(getAttr(attrs, "y") ?? 0);
    const w = Number(getAttr(attrs, "width") ?? 0);
    const h = Number(getAttr(attrs, "height") ?? 0);
    const rx = Math.min(Number(getAttr(attrs, "rx") ?? 0), w / 2, h / 2);
    if (w <= 0 || h <= 0) return null;
    return rx > 0
      ? `M${x + rx} ${y}H${x + w - rx}A${rx} ${rx} 0 0 1 ${x + w} ${y + rx}V${y + h - rx}A${rx} ${rx} 0 0 1 ${x + w - rx} ${y + h}H${x + rx}A${rx} ${rx} 0 0 1 ${x} ${y + h - rx}V${y + rx}A${rx} ${rx} 0 0 1 ${x + rx} ${y}Z`
      : `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
  }
  if (tag === "line") {
    const x1 = Number(getAttr(attrs, "x1") ?? 0);
    const y1 = Number(getAttr(attrs, "y1") ?? 0);
    const x2 = Number(getAttr(attrs, "x2") ?? 0);
    const y2 = Number(getAttr(attrs, "y2") ?? 0);
    return `M${x1} ${y1}L${x2} ${y2}`;
  }
  return null;
}

function parseScaleAroundCenter(transformAttr, slug) {
  if (!transformAttr) return 1.0;
  const m = transformAttr.match(
    /^translate\(\s*12\s+12\s*\)\s+scale\(\s*([0-9.+-]+)\s*\)\s+translate\(\s*-12\s+-12\s*\)$/
  );
  if (!m) {
    throw new Error(`Unsupported transform on ${slug}: ${transformAttr}`);
  }
  return Number(m[1]);
}

function parseMasks(markup) {
  const masks = new Map();
  const maskRegex = /<mask\s+([^>]+)>([\s\S]*?)<\/mask>/g;
  let match;
  while ((match = maskRegex.exec(markup)) !== null) {
    const id = getAttr(match[1], "id");
    if (!id) continue;
    const inner = match[2];
    const cutouts = [];
    const shapeRegex = /<(path|circle|rect|line)\s+([^>]+?)\/>/g;
    let sMatch;
    while ((sMatch = shapeRegex.exec(inner)) !== null) {
      const [, tag, attrs] = sMatch;
      const fill = getAttr(attrs, "fill");
      const stroke = getAttr(attrs, "stroke");
      const isWhiteFill = fill === "#fff" || fill === "#ffffff" || fill === "white";
      const isBlackFill = fill === "#000" || fill === "#000000" || fill === "black";
      const isBlackStroke = stroke === "#000" || stroke === "#000000" || stroke === "black";
      // Ignore the full-canvas white mask background rect; collect only black knockout shapes.
      if (isWhiteFill && !isBlackStroke) continue;
      if (!isBlackFill && !isBlackStroke) continue;
      const d = shapeToPathData(tag, attrs);
      if (!d) continue;
      const sw = Number(getAttr(attrs, "stroke-width") ?? BASE_STROKE_WIDTH);
      cutouts.push({
        d,
        filled: isBlackFill,
        stroked: isBlackStroke,
        strokeWidth: sw,
      });
    }
    masks.set(id, cutouts);
  }
  return masks;
}

function parseElementsFromMarkup(markup, slug) {
  const masks = parseMasks(markup);
  // Strip <defs>...</defs> completely so mask/clip definitions are never drawn as geometry.
  const body = markup.replace(/<defs>[\s\S]*?<\/defs>/g, "");

  const primitives = [];
  const stack = [{ hidden: false, maskId: null }];

  const tokenRegex = /<\/g>|<g(?:\s+([^>]*))?>|<(path|circle|rect|line)\s+([^>]+?)\/>/g;
  let match;
  while ((match = tokenRegex.exec(body)) !== null) {
    const token = match[0];
    if (token === "</g>") {
      if (stack.length > 1) stack.pop();
      continue;
    }
    if (token.startsWith("<g")) {
      const attrs = match[1] ?? "";
      const parent = stack[stack.length - 1];
      const opacity = getAttr(attrs, "opacity");
      const hidden = parent.hidden || (opacity !== null && Number(opacity) === 0);
      const maskAttr = getAttr(attrs, "mask");
      let maskId = parent.maskId;
      if (maskAttr) {
        const ref = maskAttr.match(/^url\(#([^)]+)\)$/);
        if (ref) maskId = ref[1];
      }
      stack.push({ hidden, maskId });
      continue;
    }

    const [, , tag, attrs] = match;
    const ctx = stack[stack.length - 1];
    if (ctx.hidden) continue;

    const opacity = getAttr(attrs, "opacity");
    if (opacity !== null && Number(opacity) === 0) continue;

    const d = shapeToPathData(tag, attrs);
    if (!d) continue;

    const fill = getAttr(attrs, "fill");
    const stroke = getAttr(attrs, "stroke");
    const filled = Boolean(fill && fill !== "none");
    // In SVG, `stroke` defaults to `none` when omitted (except `<line>`, which is always stroked).
    const stroked = tag === "line" ? stroke !== "none" : Boolean(stroke && stroke !== "none");

    const swAttr = getAttr(attrs, "stroke-width");
    const strokeWidthMultiplier = swAttr
      ? Number((Number(swAttr) / BASE_STROKE_WIDTH).toFixed(4))
      : 1.0;

    const scaleAroundCenter = parseScaleAroundCenter(getAttr(attrs, "transform"), slug);
    const maskCutouts = ctx.maskId ? (masks.get(ctx.maskId) ?? []) : [];

    primitives.push({
      d,
      filled,
      stroked,
      strokeWidthMultiplier,
      scaleAroundCenter,
      maskCutouts,
    });
  }

  return primitives;
}

const entries = [];
for (const [caseName, slug] of Object.entries(ICON_MAP)) {
  const iconFile = path.join(pkgDir, "dist/line/icons", `${slug}.js`);
  if (!fs.existsSync(iconFile)) {
    throw new Error(`Missing kubai-icons line icon: ${slug}`);
  }
  const mod = await import(pathToFileURL(iconFile).href);
  const markup = lineIconMarkup(mod.default, { size: 24, strokeWidth: BASE_STROKE_WIDTH });
  const paths = parseElementsFromMarkup(markup, slug);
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
  "import CoreGraphics",
  "import Foundation",
  "",
  "enum KubaiIconName: String, CaseIterable, Sendable, Hashable {",
  ...entries.map((e) => `    case ${e.caseName} = "${e.slug}"`),
  "}",
  "",
  "struct KubaiSVGMaskCutout: Sendable {",
  "    let pathData: String",
  "    let isStroked: Bool",
  "    let isFilled: Bool",
  "    let strokeWidth: CGFloat",
  "}",
  "",
  "struct KubaiSVGPrimitive: Sendable {",
  "    let pathData: String",
  "    let isStroked: Bool",
  "    let isFilled: Bool",
  "    let strokeWidthMultiplier: CGFloat",
  "    let scaleAroundCenter: CGFloat",
  "    let maskCutouts: [KubaiSVGMaskCutout]",
  "",
  "    init(",
  "        pathData: String,",
  "        isStroked: Bool,",
  "        isFilled: Bool,",
  "        strokeWidthMultiplier: CGFloat = 1.0,",
  "        scaleAroundCenter: CGFloat = 1.0,",
  "        maskCutouts: [KubaiSVGMaskCutout] = []",
  "    ) {",
  "        self.pathData = pathData",
  "        self.isStroked = isStroked",
  "        self.isFilled = isFilled",
  "        self.strokeWidthMultiplier = strokeWidthMultiplier",
  "        self.scaleAroundCenter = scaleAroundCenter",
  "        self.maskCutouts = maskCutouts",
  "    }",
  "}",
  "",
  "extension KubaiIconName {",
  "    var primitives: [KubaiSVGPrimitive] {",
  "        switch self {",
];

function escapeSwift(str) {
  return str.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
}

for (const entry of entries) {
  lines.push(`        case .${entry.caseName}:`);
  lines.push("            return [");
  for (const p of entry.paths) {
    const args = [
      `pathData: "${escapeSwift(p.d)}"`,
      `isStroked: ${p.stroked}`,
      `isFilled: ${p.filled}`,
    ];
    if (p.strokeWidthMultiplier !== 1.0) {
      args.push(`strokeWidthMultiplier: ${p.strokeWidthMultiplier}`);
    }
    if (p.scaleAroundCenter !== 1.0) {
      args.push(`scaleAroundCenter: ${p.scaleAroundCenter}`);
    }
    if (p.maskCutouts.length > 0) {
      const cutoutsSwift = p.maskCutouts
        .map(
          (c) =>
            `KubaiSVGMaskCutout(pathData: "${escapeSwift(c.d)}", isStroked: ${c.stroked}, isFilled: ${c.filled}, strokeWidth: ${c.strokeWidth})`
        )
        .join(", ");
      args.push(`maskCutouts: [${cutoutsSwift}]`);
    }
    lines.push(`                KubaiSVGPrimitive(${args.join(", ")}),`);
  }
  lines.push("            ]");
}

lines.push("        }");
lines.push("    }");
lines.push("}");
lines.push("");

fs.writeFileSync(outPath, lines.join("\n"), "utf8");
console.log(`Generated ${entries.length} Kubai icons -> ${outPath}`);
