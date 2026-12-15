// The landing page is static files; this only handles /download, which goes to the
// latest release's zip on GitHub. (Static assets' _redirects can't point at another
// domain on Workers, so it's done here.)
const ZIP = "https://github.com/luigiplr/ai-accounts/releases/latest/download/ai-accounts-mac.zip";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/download" || url.pathname === "/download/") {
      return Response.redirect(ZIP, 302);
    }
    return env.ASSETS.fetch(request);
  },
};
