// Turn a picture into true pixel art: shrink to a low source size, cut to a small palette, scale up crisply.
// Usage: node pixelate.mjs <in> <out> [width=480] [colours=48] [scale=4]
import { createRequire } from 'node:module';
const require = createRequire('E:/DNEP Resources/ga-games/package.json');
const sharp = require('sharp');
const [,, inp, out, w = '480', c = '48', s = '4'] = process.argv;
const W = +w, meta = await sharp(inp).metadata(), H = Math.round(W * meta.height / meta.width);
const small = await sharp(inp).resize(W, H, { kernel: 'lanczos3' })
  .png({ palette: true, colours: +c, dither: 0 }).toBuffer();
await sharp(small).resize(W * +s, H * +s, { kernel: 'nearest' }).png().toFile(out);
console.log(`${meta.width}x${meta.height} -> ${W}x${H} @ ${c} colours -> ${W * s}x${H * s}`);
