// The landing page is static files. This sends every other address (www, the
// workers.dev one) to https://aiaccounts.app, and /download to the latest
// release's zip on GitHub. (Static assets' _redirects can't point at another
// domain on Workers, so it's done here.)
const HOME = "aiaccounts.app";
const ZIP = "https://github.com/luigiplr/ai-accounts/releases/latest/download/ai-accounts-mac.zip";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/download" || url.pathname === "/download/") {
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
