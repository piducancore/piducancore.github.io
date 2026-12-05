# piducan.dev

Personal project collection for **piducancore**. Live at https://piducan.dev/.

## Develop

Node 22 or later. The static build uses Markdown-it and YAML for posts; Tone.js supplies the optional beat interaction.

```sh
npm ci
npm run dev
```

Open http://127.0.0.1:4321/. The development server rebuilds on page navigation;
refresh the browser after edits. `npm run preview` serves a fixed production build.

```sh
npm test
npm run build
```

## Edit the collection

Edit `src/projects.mjs` to add or change projects. Keep descriptions factual and
use verified public URLs. Projects without a verified live site link to their
source repository. `featured: true` selects the audio features; `downloads`
adds a project to the downloads hub. Project artwork lives in `src/render.mjs`.

- `src/render.mjs`: semantic page templates and geometric artwork.
- `public/assets/style.css`: responsive design system.
- `public/assets/site.js`: progressive enhancement for filtering and signal remix.
- `scripts/build.mjs`: explicit static output, custom domain, sitemap, robots.
- `tests/site.test.mjs`: routing boundaries, no-JS discovery, escaping, build assets.
- `PRODUCT.md`, `DESIGN.md`, `.impeccable/`: product facts and design documentation.

## Hosting and release boundaries

This is the account site repository, `piducancore/piducancore.github.io`.
GitHub Pages uses **GitHub Actions** and the existing custom domain **piducan.dev**.
The Website workflow tests and builds pull requests; main-branch pushes and manual
runs publish `dist/`. Only public build output is uploaded. Project documentation,
local paths, and design working files never ship.

The root build owns `/`, `/downloads/`, `/404.html`, and root assets. It does not
create folders or redirects for other project sites:

| Path | Owner |
| --- | --- |
| `/picadura/` | `piducancore/picadura` |
| `/buffer-uppercut/` | `piducancore/buffer-uppercut` |
| `/orgdot-webfonts/` | `piducancore/orgdot-webfonts` |

Those repositories keep their own Pages builds, GitHub Releases, release workflows,
and download catalogs. The root downloads hub links to those catalogs instead of
copying version numbers or binary URLs, so new releases require no root-site update.
Do not replace the account Pages domain, add catch-all routing, or publish the
projects' folders from this repository.

## Theme

The header offers System, Light, and Dark. System follows the device preference,
including changes while the page is open. Explicit choices use localStorage
and apply before the stylesheet renders. Without JavaScript, the device theme
still applies through CSS. Theme settings do not alter the independent project sites.

## Fonts and privacy

Archivo and Unbounded are self-hosted under the SIL Open Font License. License
texts ship beside the font files in `public/assets/`. Fonts were sourced from
Google Fonts; see `public/assets/SOURCES.md`. All artwork is original geometric
SVG, not a representation of a plugin's interface. No analytics, cookies, remote
font requests, client-side GitHub API calls, or autoplay audio.

## Rollback

Revert the relevant commit on `main`; the Website workflow republishes that version.
The earlier starter is retained in Git history. The old sample blog posts were
unmodified template content and are not represented as personal writing.

## Hidden beat prototype (local)

Run `npm ci`, `npm run build`, then `npm run preview`. Open http://127.0.0.1:4321. The production build self-hosts the locked Tone.js dependency and its license; no CDN is required. No sound starts before a trigger is clicked.

Four clues: ● beside piducancore (drums), × beside Index (hats), ~ beside About (bass), and ◇ beside Downloads (keys). They join on bar boundaries at 84 BPM. Once all are playing, the mixer reveals all four symbols with mute/solo, master filter, delay, distortion, and true effects bypass. Multiple solos combine; mute wins. Reset disposes the audio graph and clears discovery.

The synthesized two-bar sketch is temporary demonstration audio, not a published beat by the owner. The engine stays alive during enhanced navigation between `/` and `/downloads/`; child project sites use ordinary navigation and stop playback. Reloading starts a fresh discovery session. Native links and the complete project index remain usable without JavaScript. Browser audio interruptions pause the beat; playback resumes with a user click.

Validation: `npm test` includes discovery/unlock, multi-solo/mute precedence, reset, original site boundaries, and theme behavior. Browser verification covers Chrome desktop/mobile layouts, emitted audio levels, navigation continuity, mixer controls, and reset.

## Publish a blog post

Create `posts/article-name/page.md`. The folder name becomes
`https://piducan.dev/posts/article-name/`. Use lowercase words separated by hyphens.

```markdown
---
date: 2026-12-04
description: A short summary for the index and RSS feed.
draft: false
---

# Your article title

Write ordinary Markdown here.
```

Use exactly one first-level heading at the start; it supplies the page title.
Use `##` for sections, which automatically populate the article contents list.
Tables, fenced code, lists, links, and images are supported. Raw HTML is escaped.
Set `draft: true` to exclude the article and its assets from all published output;
drafts do not need a date or description until ready to publish.

Put images and downloadable files in that post's `article-assets/` folder and
link relatively, for example `[Download](article-assets/example.sh)` or
`![Descriptive alt text](article-assets/photo.webp)`. Only that assets folder is
copied; the Markdown source and other working files are not published.

Run `npm run dev` and visit `/posts/`. Refresh after editing. The build discovers
posts, sorts by date (newest first), updates the homepage, RSS at
`/posts/feed.xml`, and the sitemap. Commit and push through the existing GitHub
Pages workflow to publish. Dates are publication dates, not scheduled releases.

Code fences with a language label (such as `sh`, `ini`, `js`, `python`, or `c`)
receive Shiki syntax highlighting during the build. Colors follow Light, Dark,
and System themes without a browser-side highlighting library. Use `text` for
plain output; missing or unrecognized language labels also remain plain text.
