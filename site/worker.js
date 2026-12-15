// The landing page is static files. This sends every other address (www, the
// workers.dev one) to https://aiaccounts.app, /download to the latest release's
// disk image on GitHub and /download.zip to its zip. (Static assets' _redirects
// can't point at another domain on Workers, so it's done here.)
const HOME = "aiaccounts.app";
const RELEASES = "https://github.com/luigiplr/ai-accounts/releases";
const DMG = `${RELEASES}/latest/download/ai-accounts-mac.dmg`;
const ZIP = `${RELEASES}/latest/download/ai-accounts-mac.zip`;

// The disk image arrives a few minutes after a release's zip, and a release can
// come without one, so /download looks for it on the latest release and gives the
// zip when it isn't there. GitHub sends .../latest/download/<name> to the
// release's own .../download/<tag>/<name> whether or not the file exists; that
// address redirects to the file, or answers 404. The answer is kept for five
// minutes.
async function downloadUrl(ctx) {
  const key = new Request(`https://${HOME}/_cache/download`);
  const cache = caches.default;
  const hit = await cache.match(key);
  if (hit) return hit.text();
  let target = ZIP;
  try {
    const latest = await fetch(DMG, { method: "HEAD", redirect: "manual" });
    const tagged = latest.headers.get("location") ?? "";
    if (tagged.startsWith(`${RELEASES}/download/`)) {
      const asset = await fetch(tagged, { method: "HEAD", redirect: "manual" });
      if (asset.status >= 300 && asset.status < 400) target = tagged;
    }
  } catch {
    // GitHub unreachable: the zip's link is no worse.
  }
  ctx.waitUntil(cache.put(key, new Response(target, { headers: { "Cache-Control": "max-age=300" } })));
  return target;
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/$/, "");
    if (path === "/download") {
      return Response.redirect(await downloadUrl(ctx), 302);
    }
    if (path === "/download.zip") {
      return Response.redirect(ZIP, 302);
    }
    // The share image was og.png once; link previews cached with that address still find it.
    if (url.pathname === "/og.png") {
      return Response.redirect(`https://${HOME}/og.jpg`, 301);
    }
    if (url.hostname !== HOME) {
      return Response.redirect(`https://${HOME}${url.pathname}${url.search}`, 301);
    }
    return env.ASSETS.fetch(request);
  },
};
