import { LANGS, DEFAULT_LANG, config } from '../config.js';
import { t } from '../i18n.js';

export function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

export function langPath(lang, p = '/') {
  const clean = p.startsWith('/') ? p : `/${p}`;
  return `/${lang}${clean === '/' ? '' : clean}`;
}

export function safeJsonld(obj) {
  if (!obj) return '';
  return `<script type="application/ld+json">${JSON.stringify(obj).replace(/</g, '\\u003c')}</script>`;
}

function headMeta({ lang, path, title, description, noindex }) {
  const base = (process.env.SITE_URL || '').replace(/\/+$/, '');
  const canonical = base ? `${base}${langPath(lang, path)}` : '';
  const alternates = LANGS.map((l) => {
    const href = base ? `${base}${langPath(l, path)}` : langPath(l, path);
    return `<link rel="alternate" hreflang="${l}" href="${esc(href)}">`;
  }).join('\n  ');
  const xDefaultHref = base ? `${base}${langPath(DEFAULT_LANG, path)}` : langPath(DEFAULT_LANG, path);
  return `
  <title>${esc(title)}</title>
  <meta name="description" content="${esc(description)}">
  <meta name="robots" content="${noindex ? 'noindex,nofollow' : 'index,follow'}">
  ${canonical ? `<link rel="canonical" href="${esc(canonical)}">` : ''}
  ${alternates}
  <link rel="alternate" hreflang="x-default" href="${esc(xDefaultHref)}">
  <meta property="og:type" content="website">
  <meta property="og:title" content="${esc(title)}">
  <meta property="og:description" content="${esc(description)}">
  <meta property="og:locale" content="${esc(lang)}">`.trim();
}

function header(lang, path) {
  const L = (k) => esc(t(lang, k));
  const href = (p) => langPath(lang, p);
  const switchLinks = LANGS.map((l) => {
    const active = l === lang ? ' aria-current="true"' : '';
    return `<a href="${esc(langPath(l, path))}" hreflang="${l}"${active}>${l.toUpperCase()}</a>`;
  }).join(' ');
  return `<header class="site-header">
  <div class="wrap header-row">
    <a class="brand" href="${href('/')}">${esc(config.siteName)}</a>
    <nav class="main-nav" aria-label="main">
      <a href="${href('/marketplace')}">${L('nav.marketplace')}</a>
      <a href="${href('/articles')}">${L('nav.articles')}</a>
      <a href="${href('/plans')}">${L('nav.plans')}</a>
      <a href="${href('/advertise')}">${L('nav.advertise')}</a>
    </nav>
    <div class="header-actions" id="auth-actions" data-lang="${esc(lang)}">
      <a class="btn btn-ghost" href="${href('/auth/login')}">${L('nav.login')}</a>
      <a class="btn btn-primary" href="${href('/auth/register')}">${L('nav.register')}</a>
    </div>
    <div class="lang-switch" aria-label="language">${switchLinks}</div>
  </div>
</header>`;
}

function footer(lang) {
  const L = (k) => esc(t(lang, k));
  const href = (p) => langPath(lang, p);
  return `<footer class="site-footer">
  <div class="wrap footer-grid">
    <div>
      <strong>${esc(config.siteName)}</strong>
      <p class="muted">${L('footer.description')}</p>
    </div>
    <div>
      <a href="${href('/pages/about')}">${L('footer.about')}</a><br>
      <a href="${href('/pages/contact')}">${L('nav.advertise')}</a>
    </div>
    <div>
      <a href="${href('/pages/privacy')}">${L('footer.privacy')}</a><br>
      <a href="${href('/pages/terms')}">${L('footer.terms')}</a><br>
      <a href="${href('/pages/cookies')}">${L('footer.cookies')}</a>
    </div>
  </div>
  <div class="wrap footer-bottom muted">© ${new Date().getFullYear()} ${esc(config.siteName)}. ${L('footer.rights')}</div>
</footer>`;
}

export function layout({ lang = DEFAULT_LANG, path = '/', title, description, body = '', jsonld = null, noindex = false, scripts = '', bodyAttrs = '' }) {
  const cfg = { supabaseUrl: config.supabaseUrl, supabaseAnonKey: config.supabaseAnonKey, lang, siteName: config.siteName, adsenseClient: config.adsenseClient };
  return `<!doctype html>
<html lang="${esc(lang)}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  ${headMeta({ lang, path, title, description, noindex })}
  <link rel="stylesheet" href="/css/app.css">
  ${safeJsonld(jsonld)}
</head>
<body data-lang="${esc(lang)}" ${bodyAttrs}>
${header(lang, path)}
${body}
${footer(lang)}
<script id="app-config" type="application/json">${JSON.stringify(cfg).replace(/</g, '\\u003c')}</script>
<script type="module" src="/js/app.js"></script>
${scripts}
</body>
</html>`;
}

export function errorPage(lang, path, status, message) {
  return layout({
    lang,
    path,
    title: `${status} — ${config.siteName}`,
    description: message,
    noindex: true,
    body: `<main class="wrap"><h1>${esc(status)}</h1><p>${esc(message)}</p><p><a href="${esc(langPath(lang, '/'))}">${esc(t(lang, 'common.back'))}</a></p></main>`,
  });
}
