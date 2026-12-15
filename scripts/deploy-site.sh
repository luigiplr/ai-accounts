#!/bin/sh
# Deploys the landing page in site/ to Cloudflare Workers (static files only).
# Uses whatever Wrangler login is active; set CLOUDFLARE_API_TOKEN or
# XDG_CONFIG_HOME to pick another.
set -eu
cd "$(dirname "$0")/../site"
npx -y wrangler@4.169.1 deploy
