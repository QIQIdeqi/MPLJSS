// node tools/hd2d/manor_fx.mjs <PixelFX checkout> <output directory>
// PixelFX 5294518ce7c72e48b6100a744596e0acf57f2826. See art/manor/PIXELFX_LICENSE.txt.
import { dirname, join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { readFileSync, writeFileSync, copyFileSync, mkdirSync } from "node:fs";

const [, , library, out] = process.argv;
if (!library || !out) throw Error("Expected PixelFX checkout and output directory");
const use = name => import(pathToFileURL(join(library, "tools/lib", name)).href);
const { loadEffect, renderFrames, save, contactSheet } = await use("fxlib.mjs");
const { encodePNG } = await use("png.mjs");
mkdirSync(out, { recursive: true });

const honey = ["#340e21", "#7d2c26", "#b94c1e", "#e88221", "#ffb935", "#ffe385", "#fff5bf", "#ffffff"];
const dust = ["#271422", "#472029", "#753528", "#a65930", "#cc8852", "#ebbd7b", "#ffebbd"];
// Anchors are effect contact points, not the feet of the PixelFX demonstration actor.
const clips = [
  ["wheat", "nature/thorns", 20, [110,78], { palette: honey, glow: [honey[1],honey[3],honey[4],honey[6]] }],
  ["land", "impacts/heavy-landing", 18, null, { palette: dust, stone: "#864328" }],
  ["slam", "impacts/ground-slam", 15, null, { stone: "#814328" }],
  ["sweep", "melee/sword-slash", 24, [44,70], { palette: honey.slice(1) }],
  ["claw", "melee/double-slash", 24, [78,69]],
  ["whip", "melee/whip-crack", 30, [41,47]],
  ["snap", "impacts/parry", 20, [100,66]],
  ["bless", "holy/blessing", 16],
  ["ward", "holy/divine-shield", 18, [44,39]],
  ["break", "impacts/crit-hit", 24, [84,80]],
  ["charge", "arcane/spell-charge", 18, [59,58], { palette: honey }],
];

// Keep the seeded particle emitter, light, leaf collar and dirt from thorns.
// Replace its rising horns with short, wind-bent stalks carrying paired kernels.
async function wheat(fx) {
  let code = readFileSync(fx.file, "utf8").replaceAll("\r", "");
  const patch = (from, to) => {
    if (!code.includes(from)) throw Error("PixelFX thorns changed at " + from);
    code = code.replace(from, to);
  };
  patch("12 + 36 * k", "35 + 6 * k + Math.sin(i * 2.14) * 5");
  patch("6 + 9 * k", "4 + 2 * k");
  patch("0.12 + i * 0.075", "0.08 + i * 0.035");
  patch("1.45 + i * 0.06", "1.56 + i * 0.035");
  patch("t - s.at < 0.035", "false");
  patch("for (const s of list) {\n        const g = grown(s)",
    "for (const stalk of list) {\n        const s = { ...stalk, lean: stalk.lean + 2.6 * Math.sin(5*t - stalk.x/25) };\n        const g = grown(s)");
  const mark = "base: k * s.h * 1.05 });";
  patch(mark, mark + harvestHeads.toString().replace(/^function harvestHeads\(\) \{|\}$/g, ""));
  code = code.replace(/from "(\.\.?\/[^"]+)"/g, (_, rel) =>
    'from "' + pathToFileURL(resolve(dirname(fx.file), rel)).href + '"');
  const mod = await import("data:text/javascript;base64," + Buffer.from(code).toString("base64"));
  return { ...fx, mod };
}

function harvestHeads() {
  if (g > 0.10) {
    for (let i = 0; i < 4; i++) {
      const u = 0.49 + i * 0.13;
      const x = s.x + s.lean * u + s.hook * Math.pow(u, 2.4);
      const y = k * s.h * 1.05 - s.h * u * g;
      if (y > -2) continue;
      for (const side of [-1, 1]) {
        const a = -Math.PI / 2 + 0.2 + side * (0.81 - i * 0.095);
        const length = 9 * Math.min(g, 1);
        const dx = Math.cos(a) * length, dy = Math.sin(a) * length;
        p.line(x, y, x + dx * 1.35, y + dy * 1.65, C[5]);
        drawLeaf(p, x + dx * 0.47, y + dy * 0.46, length, 2.45, a, 0.12,
          [C[1], C[3], C[4], C[6]]);
      }
    }
  }
}

// Store one transparent atlas. Only nonempty bounds shared by the whole clip are needed.
const width = 2048, rows = [], entries = [];
let height = 0;
for (const [name,id,fps,anchor,options] of clips) {
  let fx = await loadEffect(id);
  if (name === "wheat") fx = await wheat(fx);
  const r = renderFrames(fx, { fps, actor: false, options });
  if (name === "wheat") save(join(out, "contact.png"), contactSheet(fx, r, { max: 8, zoom: 2, width: 1880 }));
  let l = r.w, t = r.h, right = 0, bottom = 0;
  for (const { clear } of r.frames) {
    for (let i = 0; i < r.w * r.h; i++) {
      if (clear[i*4+3] < 3) continue;
      const x = i % r.w, y = Math.floor(i / r.w);
      l = Math.min(l,x); right = Math.max(right,x);
      t = Math.min(t,y); bottom = Math.max(bottom,y);
    }
  }
  if (l > right || t > bottom) throw Error("Empty " + name);
  const w = right - l + 1, h = bottom - t + 1, cols = Math.floor(width/w);
  const [ax,ay] = anchor ?? fx.meta.origin;
  entries.push('\t"' + name + '": [' + [height,w,h,cols,r.n,fps].join(", ") +
    ", Vector2(" + (ax-l) + ", " + (ay-t) + ")],");
  const strip = Buffer.alloc(width * Math.ceil(r.n/cols) * h * 4);
  for (const [i, frame] of r.frames.entries()) {
    for (let y=0; y<h; y++) {
      const offset = ((y+t) * r.w + l)*4;
      strip.set(frame.clear.subarray(offset,offset+w*4), ((Math.floor(i/cols)*h+y)*width + (i%cols)*w)*4);
    }
  }
  rows.push(strip);
  height += strip.length / (4*width);
}
if (height > 4096) throw Error("Atlas too tall: " + height);
save(join(out, "harvest_fx.png"), encodePNG(width,height,Buffer.concat(rows)));
writeFileSync(join(out,"harvest_frames.gd"), [
  "extends RefCounted", "# Generated by tools/hd2d/manor_fx.mjs. Row Y, width, height, columns, count, fps, pivot.",
  "const CLIPS := {", ...entries, "}", "",
].join("\n"));
copyFileSync(join(library,"LICENSE"),join(out,"PIXELFX_LICENSE.txt"));
console.log(width, height, entries.join("\n"));
