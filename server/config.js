// Configuração do servidor. Chaves secretas NUNCA devem entrar aqui.
// A chave publishable/anon é pública por desenho (protegida por RLS no Supabase).
export const LANGS = ['pt', 'en', 'es'];
export const DEFAULT_LANG = 'pt';

export const config = {
  port: Number(process.env.PORT || 3000),
  host: '0.0.0.0',
  supabaseUrl: (process.env.SUPABASE_URL || 'https://gwalnklqegwvihlhgmnp.supabase.co').replace(/\/+$/, ''),
  supabaseAnonKey: process.env.SUPABASE_ANON_KEY || 'sb_publishable_TZDQGcJ-DYnu3sw3r6_FIQ_KhWx2gXN',
  siteName: process.env.SITE_NAME || 'Classificados',
  adsenseClient: process.env.ADSENSE_CLIENT_ID || '',
  clickSecret: process.env.CLICK_SECRET || '',
};

export function publicConfig() {
  return {
    supabaseUrl: config.supabaseUrl,
    supabaseAnonKey: config.supabaseAnonKey,
    siteName: config.siteName,
    adsenseClient: config.adsenseClient,
    langs: LANGS,
    defaultLang: DEFAULT_LANG,
  };
}
