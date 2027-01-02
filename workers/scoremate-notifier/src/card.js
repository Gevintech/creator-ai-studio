// Scoreboard picture for match notifications: home crest, score, away crest, drawn
// into a PNG by the Worker (Android shows it in the expanded notification).
// Uses only web platform APIs (DecompressionStream / CompressionStream).

const BADGE_BASE = 'https://r2.thesportsdb.com/images/media/team/badge/';
export const BADGE_FILE = /^[a-z0-9]{4,40}\.png$/i;

const str = (v) => (v == null ? '' : String(v).trim());

/** "abc123.png" from a TheSportsDB badge URL, or ''. */
export function badgeFile(url) {
  const u = str(url);
  if (!u.startsWith(BADGE_BASE)) return '';
  const f = u.slice(BADGE_BASE.length).split('/')[0];
  return BADGE_FILE.test(f) ? f : '';
}

// ---- Crest lookup by team name (live API names are often shorter) ----

const ALIASES = [
  [/\bman\b/g, 'manchester'],
  [/\butd\b/g, 'united'],
  [/\bspurs\b/g, 'tottenham'],
  [/\bwolves\b/g, 'wolverhampton'],
  [/\bnottm\b/g, 'nottingham'],
  [/\bst\b/g, 'saint'],
  [/\batl\b\.?/g, 'atletico'],
  [/\bwed\b/g, 'wednesday'],
  [/\b(psg|paris sg)\b/g, 'paris saint germain'],
  [/\bb\.\s*(m[oö]nchengladbach|dortmund)/g, 'borussia $1'],
  [/\bgladbach\b/g, 'borussia monchengladbach'],
  [/\bqpr\b/g, 'queens park rangers'],
  [/\bwest brom\b/g, 'west bromwich'],
  [/&/g, 'and'],
];
const STRIP = /\b(fc|afc|cf|sc|fk|sk|ac|cd|sd|ca|ssc|as|us|rc|sv|vfb|vfl|tsg|bsc)\b/g;

const keyOf = (s) =>
  str(s)
    .toLowerCase()
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/ø/g, 'o')
    .replace(/æ/g, 'ae')
    .replace(/ß/g, 'ss')
    .replace(/ł/g, 'l')
    .replace(/đ/g, 'd')
    .replace(/ı/g, 'i')
    .replace(/[^a-z0-9]/g, '');

/** The crest URL for a team name from {teamKey: url}, or ''. Youth and women's sides get none. */
export function crestFor(name, logos) {
  if (!logos || !str(name)) return '';
  const low = str(name).toLowerCase();
  if (/\b(u\d{2}|ii|b|women|w|reserves?)\b/.test(low)) return '';
  const tries = new Set([keyOf(low)]);
  let alias = low;
  for (const [re, to] of ALIASES) alias = alias.replace(re, to);
  tries.add(keyOf(alias));
  tries.add(keyOf(alias.replace(STRIP, ' ')));
  for (const k of tries) if (k && logos[k]) return logos[k];
  // Unique prefix match: "brighton" -> "brightonandhovealbion".
  for (const k of tries) {
    if (k.length < 5) continue;
    const hits = Object.keys(logos).filter((x) => x.startsWith(k) || (x.length >= 5 && k.startsWith(x)));
    if (hits.length === 1) return logos[hits[0]];
  }
  return '';
}

/** Picture URL for an alert, or '' when neither crest is known. */
export function cardUrl(base, m, logos, label = '') {
  const h = badgeFile(crestFor(m.home, logos));
  const a = badgeFile(crestFor(m.away, logos));
  if (!h && !a) return '';
  const q = new URLSearchParams({ h, a, s: `${m.h | 0}-${m.a | 0}` });
  if (label) q.set('l', label);
  return `${base}/card.png?${q}`;
}

// ---- PNG ----

async function inflate(bytes) {
  const s = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate'));
  return new Uint8Array(await new Response(s).arrayBuffer());
}
async function deflate(bytes) {
  const s = new Blob([bytes]).stream().pipeThrough(new CompressionStream('deflate'));
  return new Uint8Array(await new Response(s).arrayBuffer());
}

/** Decodes an 8-bit, non-interlaced PNG to RGBA, or returns null. */
export async function decodePng(buf) {
  const b = new Uint8Array(buf);
  const sig = [137, 80, 78, 71, 13, 10, 26, 10];
  if (b.length < 33 || sig.some((v, i) => b[i] !== v)) return null;
  const dv = new DataView(b.buffer, b.byteOffset, b.byteLength);
  let p = 8;
  let w = 0, h = 0, depth = 0, type = 0, interlace = 0;
  let palette = null, trns = null;
  const idat = [];
  while (p + 8 <= b.length) {
    const len = dv.getUint32(p);
    const kind = String.fromCharCode(b[p + 4], b[p + 5], b[p + 6], b[p + 7]);
    const data = b.subarray(p + 8, p + 8 + len);
    if (kind === 'IHDR') {
      w = dv.getUint32(p + 8);
      h = dv.getUint32(p + 12);
      depth = b[p + 16];
      type = b[p + 17];
      interlace = b[p + 20];
    } else if (kind === 'PLTE') palette = data;
    else if (kind === 'tRNS') trns = data;
    else if (kind === 'IDAT') idat.push(data);
    else if (kind === 'IEND') break;
    p += 12 + len;
  }
  const channels = { 0: 1, 2: 3, 3: 1, 4: 2, 6: 4 }[type];
  if (!w || !h || w > 2048 || h > 2048 || depth !== 8 || interlace || !channels || (type === 3 && !palette)) return null;
  const total = idat.reduce((n, x) => n + x.length, 0);
  const z = new Uint8Array(total);
  let o = 0;
  for (const x of idat) {
    z.set(x, o);
    o += x.length;
  }
  const raw = await inflate(z);
  const bpp = channels;
  const stride = w * bpp;
  if (raw.length < h * (stride + 1)) return null;
  const px = new Uint8Array(h * stride);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)];
    const src = y * (stride + 1) + 1;
    const row = y * stride;
    const up = row - stride;
    const top = y > 0;
    if (f === 0) px.set(raw.subarray(src, src + stride), row);
    else if (f === 1) {
      for (let x = 0; x < stride; x++) px[row + x] = (raw[src + x] + (x >= bpp ? px[row + x - bpp] : 0)) & 255;
    } else if (f === 2) {
      for (let x = 0; x < stride; x++) px[row + x] = (raw[src + x] + (top ? px[up + x] : 0)) & 255;
    } else if (f === 3) {
      for (let x = 0; x < stride; x++) px[row + x] = (raw[src + x] + (((x >= bpp ? px[row + x - bpp] : 0) + (top ? px[up + x] : 0)) >> 1)) & 255;
    } else if (f === 4) {
      for (let x = 0; x < stride; x++) {
        const a = x >= bpp ? px[row + x - bpp] : 0;
        const b2 = top ? px[up + x] : 0;
        const c = top && x >= bpp ? px[up + x - bpp] : 0;
        const pa = Math.abs(b2 - c), pb = Math.abs(a - c), pc = Math.abs(a + b2 - 2 * c);
        px[row + x] = (raw[src + x] + (pa <= pb && pa <= pc ? a : pb <= pc ? b2 : c)) & 255;
      }
    } else return null;
  }
  const out = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    const q = i * 4;
    if (type === 6) out.set(px.subarray(i * 4, i * 4 + 4), q);
    else if (type === 2) {
      out[q] = px[i * 3];
      out[q + 1] = px[i * 3 + 1];
      out[q + 2] = px[i * 3 + 2];
      out[q + 3] = trns && trns.length >= 6 && px[i * 3] === trns[1] && px[i * 3 + 1] === trns[3] && px[i * 3 + 2] === trns[5] ? 0 : 255;
    } else if (type === 3) {
      const k = px[i];
      out[q] = palette[k * 3] || 0;
      out[q + 1] = palette[k * 3 + 1] || 0;
      out[q + 2] = palette[k * 3 + 2] || 0;
      out[q + 3] = trns && k < trns.length ? trns[k] : 255;
    } else if (type === 0) {
      out[q] = out[q + 1] = out[q + 2] = px[i];
      out[q + 3] = 255;
    } else {
      out[q] = out[q + 1] = out[q + 2] = px[i * 2];
      out[q + 3] = px[i * 2 + 1];
    }
  }
  return { w, h, data: out };
}

const CRC = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c >>> 0;
  }
  return t;
})();
function crc32(bytes) {
  let c = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) c = CRC[(c ^ bytes[i]) & 255] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}
function chunk(kind, data) {
  const out = new Uint8Array(12 + data.length);
  const dv = new DataView(out.buffer);
  dv.setUint32(0, data.length);
  for (let i = 0; i < 4; i++) out[4 + i] = kind.charCodeAt(i);
  out.set(data, 8);
  dv.setUint32(8 + data.length, crc32(out.subarray(4, 8 + data.length)));
  return out;
}

/** Encodes an RGB image (3 bytes per pixel) as PNG. */
export async function encodePng(w, h, rgb) {
  const raw = new Uint8Array(h * (w * 3 + 1));
  for (let y = 0; y < h; y++) raw.set(rgb.subarray(y * w * 3, (y + 1) * w * 3), y * (w * 3 + 1) + 1);
  const ihdr = new Uint8Array(13);
  const dv = new DataView(ihdr.buffer);
  dv.setUint32(0, w);
  dv.setUint32(4, h);
  ihdr.set([8, 2, 0, 0, 0], 8);
  const parts = [new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', await deflate(raw)), chunk('IEND', new Uint8Array(0))];
  const out = new Uint8Array(parts.reduce((n, x) => n + x.length, 0));
  let o = 0;
  for (const x of parts) {
    out.set(x, o);
    o += x.length;
  }
  return out;
}

// ---- Drawing ----

const W = 576;
const H = 288;
const BG = [15, 21, 28];
const LIME = [198, 255, 61];
const GREY = [150, 162, 175];

function ellipse(cx, cy, rx, ry, from = 0, to = Math.PI * 2, n = 20) {
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const t = from + ((to - from) * i) / n;
    pts.push([cx + rx * Math.cos(t), cy + ry * Math.sin(t)]);
  }
  return pts;
}

// Stroke font: polylines in a box 0..1 wide, 0..1 high (y down). [advance, lines]
const SIX = [[0.85, 0.06], [0.55, 0], [0.25, 0.1], [0.08, 0.38], [0.06, 0.68], [0.2, 0.93], [0.5, 1], [0.8, 0.93], [0.94, 0.7], [0.82, 0.47], [0.52, 0.4], [0.22, 0.47], [0.07, 0.62]];
const GLYPHS = {
  0: [1, [ellipse(0.5, 0.5, 0.45, 0.5, 0, Math.PI * 2, 28)]],
  1: [0.7, [[[0.08, 0.22], [0.42, 0], [0.42, 1]]]],
  2: [1, [[[0.06, 0.26], [0.2, 0.06], [0.5, 0], [0.8, 0.06], [0.94, 0.27], [0.84, 0.5], [0.05, 1], [0.96, 1]]]],
  3: [1, [[[0.08, 0.1], [0.38, 0], [0.75, 0.03], [0.9, 0.22], [0.8, 0.42], [0.45, 0.48], [0.85, 0.56], [0.96, 0.78], [0.8, 0.96], [0.45, 1], [0.06, 0.9]]]],
  4: [1, [[[0.72, 1], [0.72, 0], [0.04, 0.7], [0.98, 0.7]]]],
  5: [1, [[[0.9, 0], [0.18, 0], [0.1, 0.45], [0.5, 0.38], [0.84, 0.48], [0.96, 0.72], [0.82, 0.94], [0.48, 1], [0.06, 0.9]]]],
  6: [1, [SIX]],
  7: [1, [[[0.04, 0], [0.96, 0], [0.38, 1]]]],
  8: [1, [ellipse(0.5, 0.25, 0.37, 0.25, 0, Math.PI * 2, 24), ellipse(0.5, 0.74, 0.45, 0.26, 0, Math.PI * 2, 24)]],
  9: [1, [SIX.map(([x, y]) => [1 - x, 1 - y])]],
  '-': [0.9, [[[0.15, 0.52], [0.75, 0.52]]]],
  "'": [0.3, [[[0.15, 0], [0.1, 0.25]]]],
  '+': [0.9, [[[0.1, 0.52], [0.8, 0.52]], [[0.45, 0.2], [0.45, 0.84]]]],
  H: [1, [[[0.05, 0], [0.05, 1]], [[0.95, 0], [0.95, 1]], [[0.05, 0.5], [0.95, 0.5]]]],
  T: [1, [[[0, 0], [1, 0]], [[0.5, 0], [0.5, 1]]]],
  F: [0.9, [[[0.8, 0], [0.05, 0], [0.05, 1]], [[0.05, 0.48], [0.65, 0.48]]]],
  ' ': [0.5, []],
};
const GAP = 0.28;

function textSegments(text, x0, y0, size, glyphW) {
  const segs = [];
  let x = x0;
  for (const ch of text) {
    const g = GLYPHS[ch];
    if (!g) continue;
    const [adv, lines] = g;
    for (const line of lines) {
      for (let i = 1; i < line.length; i++) {
        segs.push([x + line[i - 1][0] * glyphW * adv, y0 + line[i - 1][1] * size, x + line[i][0] * glyphW * adv, y0 + line[i][1] * size]);
      }
    }
    x += glyphW * (adv + GAP);
  }
  return { segs, width: x - x0 - glyphW * GAP };
}
function textWidth(text, glyphW) {
  let w = 0;
  let n = 0;
  for (const ch of text) {
    const g = GLYPHS[ch];
    if (!g) continue;
    w += glyphW * g[0];
    n++;
  }
  return w + Math.max(n - 1, 0) * glyphW * GAP;
}

function blend(img, x, y, col, a) {
  if (a <= 0 || x < 0 || y < 0 || x >= W || y >= H) return;
  const i = (y * W + x) * 3;
  for (let k = 0; k < 3; k++) img[i + k] = Math.round(img[i + k] * (1 - a) + col[k] * a);
}

function strokeText(img, text, cx, cy, size0, stroke0, col, maxW = Infinity) {
  const fit = Math.min(1, maxW / textWidth(text, size0 * 0.56));
  const size = size0 * fit, stroke = Math.max(3, stroke0 * fit);
  const glyphW = size * 0.56;
  const w = textWidth(text, glyphW);
  const { segs } = textSegments(text, cx - w / 2, cy - size / 2, size, glyphW);
  const r = stroke / 2;
  const x0 = Math.max(0, Math.floor(cx - w / 2 - r - 2)), x1 = Math.min(W - 1, Math.ceil(cx + w / 2 + r + 2));
  const y0 = Math.max(0, Math.floor(cy - size / 2 - r - 2)), y1 = Math.min(H - 1, Math.ceil(cy + size / 2 + r + 2));
  const bw = x1 - x0 + 1, bh = y1 - y0 + 1;
  // Squared distance to the nearest segment, filled segment by segment over its own box.
  const dist = new Float32Array(bw * bh).fill(Infinity);
  const reach = r + 1;
  for (const [ax, ay, bx, by] of segs) {
    const dx = bx - ax, dy = by - ay;
    const l = dx * dx + dy * dy;
    const sx0 = Math.max(x0, Math.floor(Math.min(ax, bx) - reach)), sx1 = Math.min(x1, Math.ceil(Math.max(ax, bx) + reach));
    const sy0 = Math.max(y0, Math.floor(Math.min(ay, by) - reach)), sy1 = Math.min(y1, Math.ceil(Math.max(ay, by) + reach));
    for (let y = sy0; y <= sy1; y++) {
      const py = y + 0.5;
      for (let x = sx0; x <= sx1; x++) {
        const px = x + 0.5;
        let t = l ? ((px - ax) * dx + (py - ay) * dy) / l : 0;
        t = t < 0 ? 0 : t > 1 ? 1 : t;
        const ex = ax + t * dx - px, ey = ay + t * dy - py;
        const dd = ex * ex + ey * ey;
        const k = (y - y0) * bw + (x - x0);
        if (dd < dist[k]) dist[k] = dd;
      }
    }
  }
  for (let y = y0; y <= y1; y++) {
    for (let x = x0; x <= x1; x++) {
      const dd = dist[(y - y0) * bw + (x - x0)];
      if (dd === Infinity) continue;
      const cov = r + 0.5 - Math.sqrt(dd);
      if (cov > 0) blend(img, x, y, col, cov > 1 ? 1 : cov);
    }
  }
}

/** Draws a decoded crest fitted in a box centred at (cx, cy), bilinear, alpha-blended. */
function drawCrest(img, crest, cx, cy, box) {
  const s = Math.min(box / crest.w, box / crest.h);
  const dw = Math.round(crest.w * s), dh = Math.round(crest.h * s);
  const ox = Math.round(cx - dw / 2), oy = Math.round(cy - dh / 2);
  const d = crest.data;
  const cw = crest.w, ch = crest.h;
  for (let y = 0; y < dh; y++) {
    const ty = oy + y;
    if (ty < 0 || ty >= H) continue;
    let sy = (y + 0.5) / s - 0.5;
    sy = sy < 0 ? 0 : sy > ch - 1 ? ch - 1 : sy;
    const yA = sy | 0, yB = yA + 1 < ch ? yA + 1 : yA, fy = sy - yA;
    for (let x = 0; x < dw; x++) {
      const tx = ox + x;
      if (tx < 0 || tx >= W) continue;
      let sx = (x + 0.5) / s - 0.5;
      sx = sx < 0 ? 0 : sx > cw - 1 ? cw - 1 : sx;
      const xA = sx | 0, xB = xA + 1 < cw ? xA + 1 : xA, fx = sx - xA;
      const p00 = (yA * cw + xA) * 4, p10 = (yA * cw + xB) * 4, p01 = (yB * cw + xA) * 4, p11 = (yB * cw + xB) * 4;
      const w00 = (1 - fx) * (1 - fy) * d[p00 + 3], w10 = fx * (1 - fy) * d[p10 + 3];
      const w01 = (1 - fx) * fy * d[p01 + 3], w11 = fx * fy * d[p11 + 3];
      const a = w00 + w10 + w01 + w11;
      if (a <= 0) continue;
      const al = a / 255;
      const i = (ty * W + tx) * 3;
      for (let k = 0; k < 3; k++) {
        const c = (d[p00 + k] * w00 + d[p10 + k] * w10 + d[p01 + k] * w01 + d[p11 + k] * w11) / a;
        img[i + k] = (img[i + k] * (1 - al) + c * al + 0.5) | 0;
      }
    }
  }
}

function drawPlaceholder(img, cx, cy, rad) {
  for (let y = Math.floor(cy - rad - 1); y <= cy + rad + 1; y++) {
    for (let x = Math.floor(cx - rad - 1); x <= cx + rad + 1; x++) {
      const d = Math.hypot(x + 0.5 - cx, y + 0.5 - cy);
      blend(img, x, y, [38, 48, 60], Math.min(1, Math.max(0, rad + 0.5 - d)));
    }
  }
}

/** The scoreboard PNG: crests (decoded, or null for a placeholder), score "2-1", optional label ("67'", "HT", "FT"). */
export async function renderCard(home, away, score, label = '') {
  const img = new Uint8Array(W * H * 3);
  for (let i = 0; i < W * H * 3; i += 3) {
    const lime = i >= (H - 6) * W * 3; // a thin lime line along the bottom, the app's accent
    img[i] = lime ? LIME[0] : BG[0];
    img[i + 1] = lime ? LIME[1] : BG[1];
    img[i + 2] = lime ? LIME[2] : BG[2];
  }
  const box = 156;
  for (const [crest, cx] of [[home, 108], [away, W - 108]]) {
    if (crest) drawCrest(img, crest, cx, H / 2 - 3, box);
    else drawPlaceholder(img, cx, H / 2 - 3, 62);
  }
  const s = /^(\d{1,2})-(\d{1,2})$/.exec(score) ? score : '0-0';
  strokeText(img, s, W / 2, H / 2 + (label ? 12 : -3), 78, 12, LIME, 176);
  if (label) strokeText(img, label, W / 2, H / 2 - 66, 28, 6, GREY);
  return encodePng(W, H, img);
}

/** GET /card.png?h=<badge file>&a=<badge file>&s=2-1&l=67' → PNG (edge-cached a day). */
export async function cardResponse(url, fetchImpl = fetch) {
  const q = url.searchParams;
  const h = str(q.get('h'));
  const a = str(q.get('a'));
  const s = str(q.get('s'));
  const l = str(q.get('l')).slice(0, 6);
  if ((h && !BADGE_FILE.test(h)) || (a && !BADGE_FILE.test(a)) || !/^\d{1,2}-\d{1,2}$/.test(s) || !/^[0-9HTF'+ ]*$/.test(l)) {
    return new Response('Bad request', { status: 400 });
  }
  const load = async (f) => {
    if (!f) return null;
    try {
      const r = await fetchImpl(`${BADGE_BASE}${f}/small`);
      if (!r.ok) return null;
      return await decodePng(await r.arrayBuffer());
    } catch {
      return null;
    }
  };
  const [hc, ac] = await Promise.all([load(h), load(a)]);
  const png = await renderCard(hc, ac, s, l);
  return new Response(png, { headers: { 'content-type': 'image/png', 'cache-control': 'public, max-age=86400' } });
}
