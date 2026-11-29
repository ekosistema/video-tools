#!/usr/bin/env node
'use strict';
/*
 * Sanity checks on the built site (run after `npm run build`):
 *   - the page shows the real VERSION and lists every module
 *   - nothing is loaded from third-party origins (fonts, scripts, styles, images)
 *   - the CSP forbids remote scripts and styles
 *   - canonical URL, robots.txt and sitemap agree with SITE_URL (and are absent when it is not set)
 *   - dist/_headers (Cloudflare Pages) carries a strict CSP and nosniff
 *   - the stylesheet and script that index.html references exist
 */
const fs = require('fs');
const path = require('path');
const { readVersion, readModules, orderedMenu } = require('./build.js');

const DIST = path.resolve(__dirname, '..', 'dist');
const problems = [];
const fail = (msg) => problems.push(msg);

function read(file) {
  const p = path.join(DIST, file);
  if (!fs.existsSync(p)) { fail('missing dist/' + file + ' (run npm run build first)'); return ''; }
  return fs.readFileSync(p, 'utf8');
}

const html = read('index.html');
const robots = read('robots.txt');
const sitemap = fs.existsSync(path.join(DIST, 'sitemap.xml')) ? read('sitemap.xml') : '';
read('output.css');
read('script.js');

const version = readVersion();
if (!html.includes('Video Tools ' + version)) fail('index.html does not show VERSION ' + version);
if (/\b3\.0\.0\b/.test(html) && version !== '3.0.0') fail('index.html still mentions the old version 3.0.0');

for (const m of readModules()) {
  if (!html.includes('>' + m.name.replace(/&/g, '&amp;') + '<')) fail('module missing from the table: ' + m.name);
}

// The module table must follow the order of the interactive menu (lib/tui.sh)
let lastRow = -1;
for (const it of orderedMenu(readModules())) {
  const pos = html.indexOf('>' + it.module.name.replace(/&/g, '&amp;') + '</th>');
  if (pos === -1) { fail('module missing from the table: ' + it.module.name); continue; }
  if (pos < lastRow) fail('module table is out of order at: ' + it.module.name);
  lastRow = pos;
}
if (html.includes('Interactive mode</span>') || html.includes('text-fuchsia-400')) fail('the terminal mock-up of the menu is back: it was removed on purpose');

// Subresources must be same-origin: look at every src/href/url() that is not a plain link
const remote = [];
for (const m of html.matchAll(/<(script|img|source|iframe)\b[^>]*?src="(https?:)?\/\/[^"]+"/g)) {
  remote.push(m[0].slice(0, 90));
}
// <link> only matters when it makes the browser fetch or connect (canonical/icon are metadata)
for (const m of html.matchAll(/<link\b[^>]*>/g)) {
  const tag = m[0];
  if (/rel="(stylesheet|preload|modulepreload|prefetch|preconnect|dns-prefetch)"/.test(tag) && /href="(https?:)?\/\//.test(tag)) {
    remote.push(tag.slice(0, 90));
  }
}
if (remote.length) fail('third-party subresources found:\n    ' + remote.join('\n    '));
if (/unpkg\.com|googleapis\.com|gstatic\.com|cdn\.jsdelivr/.test(html)) fail('index.html references a CDN');

const csp = (html.match(/Content-Security-Policy"\s+content="([^"]*)"/) || [])[1] || '';
if (!/script-src 'self'(;|$)/.test(csp)) fail("CSP must restrict script-src to 'self'");
if (/unsafe-inline|unsafe-eval/.test(csp)) fail('CSP must not allow unsafe-inline/unsafe-eval');
if (/https?:/.test(csp)) fail('CSP must not whitelist remote origins');

const canonical = (html.match(/<link rel="canonical" href="([^"]+)"/) || [])[1];
const siteUrl = process.env.SITE_URL ? process.env.SITE_URL.trim().replace(/\/?$/, '/') : '';
if (siteUrl) {
  if (canonical !== siteUrl) fail('canonical link (' + canonical + ') does not match SITE_URL (' + siteUrl + ')');
  if (!robots.includes('Sitemap: ' + siteUrl + 'sitemap.xml')) fail('robots.txt sitemap does not match SITE_URL');
  if (!sitemap.includes('<loc>' + siteUrl + '</loc>')) fail('sitemap.xml does not list SITE_URL');
} else {
  if (canonical) fail('a canonical link was emitted without SITE_URL');
  if (sitemap) fail('sitemap.xml was emitted without SITE_URL');
}

// Cloudflare Pages reads security headers from dist/_headers: they must exist and match the meta CSP intent
const headers = read('_headers');
if (!/Content-Security-Policy:[^\n]*script-src 'self'/.test(headers)) fail("_headers must set a CSP with script-src 'self'");
if (!/Content-Security-Policy:[^\n]*frame-ancestors 'none'/.test(headers)) fail("_headers CSP must include frame-ancestors 'none'");
if (/Content-Security-Policy:[^\n]*(unsafe-inline|unsafe-eval|https?:)/.test(headers)) fail('_headers CSP must not allow unsafe-* or remote origins');
if (!/X-Content-Type-Options: nosniff/.test(headers)) fail('_headers must set X-Content-Type-Options: nosniff');

if (!html.includes('href="./output.css"')) fail('stylesheet link is not ./output.css');
if (!html.includes('src="./script.js"')) fail('script tag is not ./script.js');

if (problems.length) {
  console.error('Site check failed:\n  - ' + problems.join('\n  - '));
  process.exit(1);
}
console.log('Site check passed (' + readModules().length + ' modules, version ' + version + ', same-origin only).');
