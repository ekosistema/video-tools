#!/usr/bin/env node
'use strict';
/*
 * Builds the static site into html/dist from the repository itself, so the page can
 * never drift from the code:
 *   - version        <- ../VERSION
 *   - command table  <- MODULE_NAME / MODULE_DESCRIPTION / MODULE_COMMAND in ../modules/*.sh
 *   - test count     <- @test entries in ../tests/bats/*.bats
 *   - icons          <- lucide-static (inlined as SVG, no runtime icon library)
 * CSS is produced separately by tailwindcss (npm run build:css).
 *
 * SITE_URL (env) is the production URL (for example https://video-tools.example.com/). It feeds
 * the canonical link, og:url, robots.txt and sitemap.xml. When it is not set, none of those are
 * emitted: a wrong canonical is worse than none, so previews and local builds stay clean.
 * Everything in html/public is copied to dist as is (Cloudflare Pages reads _headers from there).
 */
const fs = require('fs');
const path = require('path');

const HTML_DIR = path.resolve(__dirname, '..');
const ROOT = path.resolve(HTML_DIR, '..');
const DIST = path.join(HTML_DIR, 'dist');
const SITE_URL = process.env.SITE_URL ? process.env.SITE_URL.trim().replace(/\/?$/, '/') : '';

const NUMBER_WORDS = ['Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten',
  'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen', 'Twenty',
  'Twenty-one', 'Twenty-two', 'Twenty-three', 'Twenty-four', 'Twenty-five', 'Twenty-six', 'Twenty-seven',
  'Twenty-eight', 'Twenty-nine', 'Thirty'];

function escapeHtml(text) {
  return String(text).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function readVersion() {
  return fs.readFileSync(path.join(ROOT, 'VERSION'), 'utf8').trim();
}

// Same three variables bin/video-tools greps for; one value per line, double-quoted.
function readModules() {
  const dir = path.join(ROOT, 'modules');
  return fs.readdirSync(dir)
    .filter((f) => f.endsWith('.sh') && !f.startsWith('_'))
    .sort()
    .map((file) => {
      const src = fs.readFileSync(path.join(dir, file), 'utf8');
      const pick = (key) => {
        const m = src.match(new RegExp('^' + key + '="([^"]*)"', 'm'));
        return m ? m[1] : '';
      };
      return { file, name: pick('MODULE_NAME'), description: pick('MODULE_DESCRIPTION'), command: pick('MODULE_COMMAND') };
    })
    .filter((m) => m.name && m.command);
}

function countTests() {
  const dir = path.join(ROOT, 'tests', 'bats');
  if (!fs.existsSync(dir)) return 0;
  return fs.readdirSync(dir)
    .filter((f) => f.endsWith('.bats'))
    .reduce((sum, f) => sum + (fs.readFileSync(path.join(dir, f), 'utf8').match(/^@test /gm) || []).length, 0);
}

// Inline a lucide icon: keeps the page free of any icon runtime or CDN
function icon(name, classes) {
  const file = path.join(HTML_DIR, 'node_modules', 'lucide-static', 'icons', name + '.svg');
  if (!fs.existsSync(file)) throw new Error('Unknown lucide icon: ' + name + ' (run npm install in html/)');
  const svg = fs.readFileSync(file, 'utf8');
  const inner = svg.replace(/^[\s\S]*?<svg[^>]*>/, '').replace(/<\/svg>\s*$/, '').trim().replace(/\s*\n\s*/g, ' ');
  return '<svg class="' + escapeHtml(classes) + '" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" ' +
    'stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">' +
    inner + '</svg>';
}

// The interactive menu groups and orders its entries with TUI_GROUPS in lib/tui.sh: read it from there so
// the page shows exactly the numbers a user sees in the terminal. Modules that are not listed come last,
// under "MORE", like in the menu.
function readMenuGroups() {
  const src = fs.readFileSync(path.join(ROOT, 'lib', 'tui.sh'), 'utf8');
  const block = (src.match(/^TUI_GROUPS=\(\n([\s\S]*?)^\)/m) || [])[1] || '';
  return [...block.matchAll(/^\s*"([^|"]+)\|([^"]*)"/gm)].map((m) => ({
    heading: m[1].trim(),
    commands: m[2].trim().split(/\s+/).filter(Boolean),
  }));
}

// -> [{ number, group, module }] in menu order (numbers start at 1, as in the terminal)
function orderedMenu(modules) {
  const byCommand = new Map(modules.map((m) => [m.command, m]));
  const placed = new Set();
  const items = [];
  for (const g of readMenuGroups()) {
    for (const cmd of g.commands) {
      const m = byCommand.get(cmd);
      if (m && !placed.has(cmd)) {
        placed.add(cmd);
        items.push({ group: g.heading, module: m });
      }
    }
  }
  for (const m of modules) {
    if (!placed.has(m.command)) items.push({ group: 'MORE', module: m });
  }
  return items.map((it, i) => ({ number: i + 1, group: it.group, module: it.module }));
}

// (The module table below uses this order too: the same groups and numbers as the menu.)
// "N. Name" lines as plain text, one per entry: the form the tests compare with the real menu
function menuLines(modules) {
  return orderedMenu(modules || readModules()).map((it) => it.number + '. ' + it.module.name);
}

function moduleRows(modules) {
  return orderedMenu(modules).map(({ module: m }) => [
    '            <tr class="hover:bg-white/[0.02] transition">',
    '              <th scope="row" class="px-6 py-4 font-medium text-white text-left">' + escapeHtml(m.name) + '</th>',
    '              <td class="px-6 py-4 font-mono text-sky-300 hidden sm:table-cell">' + escapeHtml(m.command) + ' -i &lt;file&gt;</td>',
    '              <td class="px-6 py-4 text-slate-400">' + escapeHtml(m.description) + '</td>',
    '            </tr>',
  ].join('\n')).join('\n');
}


function render(template, values) {
  return template
    .replace(/\{\{icon:([a-z0-9-]+)\|([^}]*)\}\}/g, (_, name, classes) => icon(name, classes))
    .replace(/\{\{([A-Z_]+)\}\}/g, (match, key) => {
      if (!(key in values)) throw new Error('Template placeholder without a value: ' + match);
      return values[key];
    });
}

function copyDir(from, to) {
  if (!fs.existsSync(from)) return;
  for (const entry of fs.readdirSync(from, { withFileTypes: true })) {
    const src = path.join(from, entry.name);
    const dst = path.join(to, entry.name);
    if (entry.isDirectory()) { fs.mkdirSync(dst, { recursive: true }); copyDir(src, dst); }
    else fs.copyFileSync(src, dst);
  }
}

function build() {
  const version = readVersion();
  const modules = readModules();
  const tests = countTests();
  const values = {
    VERSION: escapeHtml(version),
    CANONICAL_TAGS: SITE_URL
      ? '  <link rel="canonical" href="' + escapeHtml(SITE_URL) + '">\n  <meta property="og:url" content="' + escapeHtml(SITE_URL) + '">'
      : '  <!-- SITE_URL not set at build time: no canonical, og:url or sitemap -->',
    MODULE_COUNT: String(modules.length),
    MODULE_COUNT_WORD: NUMBER_WORDS[modules.length] || String(modules.length),
    TEST_COUNT: String(tests),
    MODULE_ROWS: moduleRows(modules),
  };

  const template = fs.readFileSync(path.join(HTML_DIR, 'src', 'index.template.html'), 'utf8');
  fs.mkdirSync(DIST, { recursive: true });
  fs.writeFileSync(path.join(DIST, 'index.html'), render(template, values));
  fs.copyFileSync(path.join(HTML_DIR, 'script.js'), path.join(DIST, 'script.js'));
  copyDir(path.join(HTML_DIR, 'public'), DIST);
  if (SITE_URL) {
    fs.writeFileSync(path.join(DIST, 'robots.txt'), 'User-agent: *\nAllow: /\nSitemap: ' + SITE_URL + 'sitemap.xml\n');
    fs.writeFileSync(path.join(DIST, 'sitemap.xml'),
      '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' +
      '  <url><loc>' + escapeHtml(SITE_URL) + '</loc></url>\n</urlset>\n');
  } else {
    fs.writeFileSync(path.join(DIST, 'robots.txt'), 'User-agent: *\nAllow: /\n');
    console.warn('Warning: SITE_URL is not set, so canonical, og:url and sitemap.xml were skipped.');
  }

  console.log('Built dist/index.html: v' + version + ', ' + modules.length + ' modules, ' + tests + ' tests, ' + (SITE_URL || 'no SITE_URL'));
}

if (require.main === module) build();
module.exports = { readVersion, readModules, countTests, escapeHtml, orderedMenu, menuLines };
