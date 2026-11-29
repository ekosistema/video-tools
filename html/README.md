# Site (html/)

Static landing page, generated from the repository so it cannot drift from the code:

| On the page | Comes from |
|-------------|------------|
| Version | `../VERSION` |
| Command table and the interactive-menu list | `MODULE_NAME`, `MODULE_DESCRIPTION`, `MODULE_COMMAND` in `../modules/*.sh` |
| "N automated tests" | `@test` entries in `../tests/bats/*.bats` |
| Icons | `lucide-static`, inlined as SVG at build time |

There are no web fonts, no CDN scripts and no third-party requests: the page loads one stylesheet and one script from its own origin, and the CSP (`<meta>` and `_headers`) forbids anything else.

## Commands

```bash
cd html
npm ci               # install (lockfile is committed)
npm run build        # dist/index.html, output.css, script.js, robots.txt, _headers
npm run check        # fails on stale version, missing modules, third-party resources, weak CSP
npm run dev          # build once, then rebuild the CSS on change
```

Edit `src/index.template.html` (never `dist/`), `script.js`, `src/input.css` or `public/`. Everything in `public/` is copied to `dist/` as is.

## Cloudflare Pages

The site is deployed by Cloudflare's Git integration: every push builds it, no GitHub Action deploys anything.

| Setting | Value |
|---------|-------|
| Framework preset | None |
| Root directory | `html` |
| Build command | `npm ci && npm run build` |
| Build output directory | `dist` |
| Node version | read from `html/.node-version` (22) |
| Environment variable (Production) | `SITE_URL` = the production URL, for example `https://video-tools.example.com/` |

Notes:

- The root directory only changes the working folder: Cloudflare still clones the whole repository, which the build needs to read `../VERSION` and `../modules`.
- `SITE_URL` feeds the canonical link, `og:url`, `robots.txt` and `sitemap.xml`. If it is not set (previews, local builds) none of them is emitted, so a preview can never claim to be the canonical page. Set it for **Production only**.
- Optional: under Build watch paths, include `html/*`, `VERSION`, `modules/*` and `tests/bats/*` so unrelated commits do not trigger a build.
- `public/_headers` configures the security headers (CSP with `frame-ancestors 'none'`, `nosniff`, referrer and permissions policies) and cache lifetimes.
- `.github/workflows/site.yml` builds and checks the page on pull requests, so a broken page is caught before Cloudflare sees it.
