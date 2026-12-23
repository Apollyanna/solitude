#!/usr/bin/env node
// Build check: validates every JS module in the repo parses and that the
// rendering layer works. No bundler: the app is plain HTML/CSS/JS served by
// the Node server.
import { execFileSync } from 'node:child_process';
import { readdirSync, statSync } from 'node:fs';
import { join, relative, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const dirs = ['server', 'scripts', 'public/js', 'tests'];

function listJs(dir) {
  const out = [];
  let entries;
  try {
    entries = readdirSync(dir);
  } catch {
    return out;
  }
  for (const name of entries) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) out.push(...listJs(full));
    else if (/\.(m?js)$/.test(name)) out.push(full);
  }
  return out;
}

let count = 0;
for (const d of dirs) {
  for (const file of listJs(join(root, d))) {
    try {
      execFileSync(process.execPath, ['--check', file], { stdio: 'pipe' });
      count += 1;
    } catch (err) {
      console.error(`Syntax error in ${relative(root, file)}`);
      console.error(err.stderr?.toString() || err.message);
      process.exit(1);
    }
  }
}

// Smoke-render the layout shell so template errors fail the build.
const { layout } = await import('../server/lib/html.js');
const { t } = await import('../server/i18n.js');
const html = layout({
  lang: 'pt',
  path: '/',
  title: t('pt', 'home_title'),
  description: t('pt', 'home_sub'),
  body: '<main id="app"></main>',
});
if (!html.includes('<!doctype html>') || !html.includes('hreflang="en"')) {
  console.error('Layout smoke check failed');
  process.exit(1);
}

console.log(`build ok: ${count} JS files parsed, layout rendered`);
