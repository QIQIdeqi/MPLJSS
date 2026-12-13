// Export the selected frames from the unmodified upstream PixelFX modules.
// Usage: node tools/bake_eleven_pixelfx.mjs PATH_TO_PIXELFX_CHECKOUT [simple_family|resonance_ultimate]
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

if (!process.argv[2]) throw new Error('Pass the path to the PixelFX checkout.');
const upstream = resolve(process.argv[2]);
const { loadEffect, renderFrames } = await import(pathToFileURL(join(upstream, 'tools/lib/fxlib.mjs')));
const { encodePNG } = await import(pathToFileURL(join(upstream, 'tools/lib/png.mjs')));
const project = fileURLToPath(new URL('../', import.meta.url));
// Each optional pass exports its own textures and registry.
const simple = process.argv[3] === 'simple_family';
const ultimate = process.argv[3] === 'resonance_ultimate';
const resourceDir = ultimate ? 'art/vfx/resonance_ultimate' : (simple ? 'art/vfx/simple_family' : 'art/vfx/eleven/sheets');
const destination = join(project, resourceDir);
mkdirSync(destination, { recursive: true });
const frames = 24;
const columns = 6;

function writeChanged(file, contents) {
  if (!existsSync(file) || !readFileSync(file).equals(Buffer.from(contents))) {
    writeFileSync(file, contents);
  }
}

function bounds(rgba, width, crop) {
  const [left, top, w, h] = crop;
  let x0 = left + w, y0 = top + h, x1 = -1, y1 = -1;
  for (let y = top; y < top + h; y++) {
    for (let x = left; x < left + w; x++) {
      if (rgba[(y * width + x) * 4 + 3] < 5) continue;
      x0 = Math.min(x0, x); x1 = Math.max(x1, x);
      y0 = Math.min(y0, y); y1 = Math.max(y1, y);
    }
  }
  if (x1 < x0) return null;
  return [x0, y0, x1, y1];
}

// Follow the opaque body so the throw of a spark or a tail of faint dust
// doesn't move the actor away from its combat anchor.
function bodyCenter(rgba, width, box) {
  let xSum = 0, ySum = 0, count = 0;
  for (let y = box[1]; y <= box[3]; y++) {
    for (let x = box[0]; x <= box[2]; x++) {
      if (rgba[(y * width + x) * 4 + 3] < 200) continue;
      xSum += x; ySum += y; count++;
    }
  }
  return count ? [Math.round(xSum / count), Math.round(ySum / count)] :
    [Math.floor((box[0] + box[2]) / 2), Math.floor((box[1] + box[3]) / 2)];
}

async function bake(key, spec) {
  const fx = await loadEffect(spec.source);
  // A few modules draw silhouettes or scenery as part of their own effect
  // even with actor/background compositing disabled. Isolate the local copy.
  if (spec.noActorMask) fx.meta.actor = false;
  if (spec.foregroundOnly) {
    const create = fx.mod.create;
    fx.mod.create = options => ({ ...create(options), drawBack: undefined });
  }
  const rendered = renderFrames(fx, { actor: false, bg: 'none', seed: spec.seed ?? 1, options: spec.options ?? {} });
  const crop = spec.crop ?? [0, 0, rendered.w, rendered.h];
  if (crop[0] < 0 || crop[1] < 0 || crop[0] + crop[2] > rendered.w || crop[1] + crop[3] > rendered.h)
    throw new Error(key + ': crop exceeds source canvas');
  const [start, end] = spec.range ?? [0, 1];
  if (!(start >= 0 && start <= end && end <= 1)) throw new Error(key + ': invalid source range');
  const samples = Array.from({ length: frames }, (_, f) => {
    const time = start + (end - start) * f / (frames - 1);
    const rgba = rendered.frames[Math.round(time * (rendered.n - 1))].clear;
    const box = bounds(rgba, rendered.w, crop);
    // A directional spray is deliberately asymmetric. Keep its strike on the
    // supplied source pixel rather than following the flying fragments.
    const center = box ? spec.pivot ?? (spec.stabilize ? bodyCenter(rgba, rendered.w, box) : null) : null;
    return { rgba, box, center };
  });
  const boxes = samples.map(f => f.box).filter(Boolean);
  if (!boxes.length) throw new Error(key + ': no visible pixels in selection');
  const left = Math.min(...boxes.map(b => b[0])), top = Math.min(...boxes.map(b => b[1]));
  const stableSpan = axis => 1 + 2 * Math.max(...samples.filter(f => f.box).map(({ box, center }) =>
    Math.max(center[axis] - box[axis], box[axis + 2] - center[axis])));
  const cellW = spec.stabilize || spec.pivot ? stableSpan(0) : Math.max(...boxes.map(b => b[2])) - left + 1;
  const cellH = spec.stabilize || spec.pivot ? stableSpan(1) : Math.max(...boxes.map(b => b[3])) - top + 1;
  const w = columns * cellW, h = (frames / columns) * cellH, sheet = new Uint8Array(w * h * 4);
  for (const [i, { rgba, box, center }] of samples.entries()) {
    if (!box) continue;
    const [x0, y0, x1, y1] = box, bw = x1 - x0 + 1, bh = y1 - y0 + 1;
    const dx = (i % columns) * cellW + (center ? Math.floor(cellW / 2) + x0 - center[0] : x0 - left);
    const dy = Math.floor(i / columns) * cellH + (center ? Math.floor(cellH / 2) + y0 - center[1] : y0 - top);
    for (let y = 0; y < bh; y++) {
      const offset = ((y0 + y) * rendered.w + x0) * 4;
      sheet.set(rgba.subarray(offset, offset + bw * 4), ((dy + y) * w + dx) * 4);
    }
  }
  writeChanged(join(destination, key + '.png'), encodePNG(w, h, sheet));
  console.log(key, spec.source, cellW + 'x' + cellH);
}

const keys = new Set();
const recipeDir = join(project, 'tools/eleven_remix');
const groups = ultimate || simple ? [process.argv[3] + '.json'] : ['star.json', 'crystal.json', 'aether.json', ...readdirSync(recipeDir).filter(name => name.endsWith('_recipes.json')).sort()];
for (const group of groups) {
  const recipes = JSON.parse(readFileSync(join(recipeDir, group), 'utf8').replace(/^\uFEFF/, ''));
  for (const [key, spec] of Object.entries(recipes)) {
    if (!/^[a-z0-9_]+$/.test(key) || keys.has(key)) throw new Error('Invalid or duplicate sheet key: ' + key);
    keys.add(key);
    await bake(key, spec);
  }
}
const dictionary = [...keys].map(key => '\t"' + key + '": preload("res://' + resourceDir + '/' + key + '.png"),').join('\n');
const registry = ultimate ? 'resonance_ultimate_sheets.gd' : (simple ? 'simple_family_sheets.gd' : 'eleven_pixelfx_sheets.gd');
writeChanged(join(project, 'scripts', registry), '# Generated by tools/bake_eleven_pixelfx.mjs\nextends RefCounted\n\nconst SHEETS := {\n' + dictionary + '\n}\n');
