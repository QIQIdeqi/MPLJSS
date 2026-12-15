// Run with Node and a checkout of the commit specified in the atlas SOURCE.md.
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

if (!process.argv[2]) throw Error("Usage: node bake.mjs <upstream-pixelfx-checkout> [output-directory]");
const upstream = resolve(process.argv[2]);
const here = dirname(fileURLToPath(import.meta.url));
const output = resolve(process.argv[3] ?? join(here, "../../../../02_Prototype/AlchemyGodot/art/vfx/pixelfx_ice_wind"));
const upstreamUrl = (path) => pathToFileURL(join(upstream, path)).href;
const { createFrame, clearFrame, createFx, composite } = await import(upstreamUrl("src/core/index.js"));
const { encodePNG } = await import(upstreamUrl("tools/lib/png.mjs"));

const linear = (from, to, length) => Array.from({ length }, (_, i) => from + (to - from) * i / (length - 1));
const ice = ["#162748", "#254970", "#386c9a", "#549cc1", "#78cbea", "#b2e7f3", "#ddf9f7", "#ffffff"];
const wind = ["#153b3d", "#235551", "#36796c", "#53a78d", "#7ac9aa", "#a7e1c9", "#d5f6dd", "#f7fff1"];
const water = ["#102646", "#184568", "#236389", "#298ab0", "#56b9cf", "#89dce6", "#c4f2ef", "#ffffff"];

function crestAt(t) {
  if (t < 1.2) return -80 + 36 * (1 - Math.cos(Math.PI * t / 1.2));
  return -8 + 30 * (1 - (1 - Math.min(1, (t - 1.2) / 1.4)) ** 3);
}

const sheets = [
  {
    name: "ice_wall", source: "ice/ice-spikes", options: { palette: ice, reach: 48, height: 54 },
    w: 104, h: 96, crop: () => [-1, 18],
    times: [...linear(0.08, 0.49, 8), ...linear(0.54, 1.19, 8), ...linear(1.37, 2.14, 8)],
  },
  {
    name: "frost_nova", source: "ice/frost-nova", options: { palette: ice, reach: 80 },
    w: 224, h: 112, crop: () => [32, 66],
    times: [...linear(0.24, 0.44, 4), ...linear(0.48, 1.05, 12), ...linear(1.13, 2.70, 8)],
  },
  {
    name: "wind_burst", source: "ice/frost-breath", options: { palette: wind, spread: 0.24 },
    w: 184, h: 104, crop: () => [0, 0], times: linear(0, 1.15, 24),
  },
  {
    name: "tide_mirror", source: "water/water-orb", options: { palette: water },
    w: 80, h: 80, crop: () => [10, 8], times: linear(0, 2.875, 24),
    // Remove the gallery ground's caustic, floor ripples and long drips outside the hovering lens.
    mask: (x, y) => Math.min(1, Math.max(0, (38 - Math.hypot(x - 40, y - 40)) / 8)),
  },
  {
    name: "tide_wave", source: "water/wave-crash", options: { palette: water },
    w: 140, h: 96, crop: (t) => [Math.round(112 + crestAt(t) - 68), 14],
    times: [...linear(0.24, 1.10, 10), ...linear(1.14, 1.40, 6), ...linear(1.49, 2.52, 8)],
  },
];

async function effectModule(sheet) {
  const url = upstreamUrl("src/fx/" + sheet.source + ".js");
  if (sheet.name !== "tide_wave") return import(url);
  // Only the sea background is specific to the upstream demo. The crest, lip, foam and drops stand alone.
  const source = readFileSync(new URL(url), "utf8");
  if (!source.includes("      sea(p, fade);")) throw Error("Unexpected wave source revision.");
  const adapted = source.replace("      sea(p, fade);", "").replace(/from "(\.[^"]+)"/g,
    (_, relative) => 'from "' + new URL(relative, url).href + '"');
  return import("data:text/javascript;base64," + Buffer.from(adapted).toString("base64"));
}

function edgeOpacity(x, y, w, h) {
  // The glow and stray particles at a crop boundary should fade into the next transparent tile.
  return Math.min(1, Math.max(0, Math.min(x, y, w - 1 - x, h - 1 - y) / 4));
}

async function bake(sheet) {
  const mod = await effectModule(sheet);
  const [sw, sh] = mod.meta.size;
  const [x, y] = mod.meta.origin;
  const instance = createFx(mod, { x, y, ...sheet.options });
  const frame = createFrame(sw, sh);
  const pixels = new Uint8ClampedArray(sw * sh * 4);
  const sheetWidth = sheet.w * 8;
  const atlas = Buffer.alloc(sheetWidth * sheet.h * 3 * 4);
  let previousTick = 0;
  for (const [i, time] of sheet.times.entries()) {
    const tick = Math.round(time * 60);
    for (let t = previousTick; t < tick; t++) instance.update(1 / 60);
    previousTick = tick;
    clearFrame(frame);
    instance.draw(frame);
    composite(frame, pixels, null);
    const [left, top] = sheet.crop(tick / 60);
    for (let dy = 0; dy < sheet.h; dy++) {
      for (let dx = 0; dx < sheet.w; dx++) {
        const sx = left + dx, sy = top + dy;
        if (sx < 0 || sy < 0 || sx >= sw || sy >= sh) continue;
        const src = 4 * (sw * sy + sx);
        const alpha = Math.round(pixels[src + 3] * edgeOpacity(dx, dy, sheet.w, sheet.h) * (sheet.mask?.(dx, dy) ?? 1));
        if (alpha <= 2) continue;
        const dst = 4 * (sheetWidth * (Math.floor(i / 8) * sheet.h + dy) + i % 8 * sheet.w + dx);
        atlas[dst] = pixels[src];
        atlas[dst + 1] = pixels[src + 1];
        atlas[dst + 2] = pixels[src + 2];
        atlas[dst + 3] = alpha;
      }
    }
  }
  writeFileSync(join(output, sheet.name + ".png"), encodePNG(sheetWidth, sheet.h * 3, atlas));
}

mkdirSync(output, { recursive: true });
for (const sheet of sheets) await bake(sheet);
