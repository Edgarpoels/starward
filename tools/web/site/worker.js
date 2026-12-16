// Project Starward web version. Serves the Godot build; the two big files are
// stored in parts (Cloudflare's 25 MiB limit) and joined here on the way out.
import BIG from "./big_files.json";

export default {
  async fetch(req, env, ctx) {
    const url = new URL(req.url);
    const big = BIG[url.pathname];
    if (!big) return env.ASSETS.fetch(req);
    const headers = {
      "content-type": big.type,
      "content-length": String(big.size),
      "cache-control": "public, max-age=3600",
    };
    if (req.method === "HEAD") return new Response(null, { headers });
    const { readable, writable } = new FixedLengthStream(big.size);
    const pump = (async () => {
      for (let i = 0; i < big.parts; i++) {
        const r = await env.ASSETS.fetch(new URL(url.pathname + ".part" + i, url));
        if (!r.ok) { await writable.abort("missing part " + i); return; }
        await r.body.pipeTo(writable, { preventClose: true });
      }
      await writable.close();
    })();
    ctx.waitUntil(pump);
    return new Response(readable, { headers });
  },
};
