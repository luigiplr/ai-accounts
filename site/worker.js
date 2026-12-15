// The landing page is static files. This sends www to https://aiaccounts.app, and
// /download to the latest release's zip on GitHub. The workers.dev address serves
// the page too (its canonical link points at aiaccounts.app). (Static assets' _redirects can't point at another
// domain on Workers, so it's done here.)
const HOME = "aiaccounts.app";
const ZIP = "https://github.com/luigiplr/ai-accounts/releases/latest/download/ai-accounts-mac.zip";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/download" || url.pathname === "/download/") {
      return Response.redirect(ZIP, 302);
    }
    if (url.hostname === `www.${HOME}`) {
      return Response.redirect(`https://${HOME}${url.pathname}${url.search}`, 301);
    }
    return env.ASSETS.fetch(request);
  },
};
