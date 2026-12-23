// Configuração do servidor. Chaves secretas ficam apenas em variáveis de ambiente
// do servidor e nunca são enviadas ao navegador (publicConfig só expõe dados públicos).
export const LANGS = ['pt', 'en', 'es'];
export const DEFAULT_LANG = 'pt';

export const config = {
  port: Number(process.env.PORT || 3000),
  host: '0.0.0.0',
  supabaseUrl: (process.env.SUPABASE_URL || '').replace(/\/+$/, ''),
  supabaseAnonKey: process.env.SUPABASE_ANON_KEY || process.env.SUPABASE_PUBLISHABLE_KEY || '',
  supabaseServiceKey: process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_SECRET_KEY || '',
  siteName: process.env.SITE_NAME || 'Classificados',
  siteUrl: (process.env.SITE_URL || '').replace(/\/+$/, ''),
  adsenseClient: process.env.ADSENSE_CLIENT_ID || '',
  stripeSecretKey: process.env.STRIPE_SECRET_KEY || '',
  stripeWebhookSecret: process.env.STRIPE_WEBHOOK_SECRET || '',
  stripePriceIdPro: process.env.STRIPE_PRICE_ID || '',
};

export function publicConfig() {
  return {
    supabaseUrl: config.supabaseUrl,
    supabaseAnonKey: config.supabaseAnonKey,
    siteName: config.siteName,
    siteUrl: config.siteUrl,
    adsenseClient: config.adsenseClient,
    langs: LANGS,
    defaultLang: DEFAULT_LANG,
  };
}
