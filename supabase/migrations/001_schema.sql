-- ============================================================================
-- 001_schema.sql — Estrutura base da plataforma
-- Executar em: Supabase → SQL Editor (ou `supabase db push`).
-- Idempotente: pode ser reaplicado sem destruir dados existentes.
-- ============================================================================

create extension if not exists "pgcrypto";
create extension if not exists "pg_trgm";

-- ----------------------------------------------------------------------------
-- Tabelas de referência
-- ----------------------------------------------------------------------------
create table if not exists public.languages (
  code text primary key check (length(code) between 2 and 5),
  name text not null,
  active boolean not null default true,
  sort_order int not null default 0
);

create table if not exists public.currencies (
  code text primary key check (length(code) = 3),
  name text not null,
  symbol text not null,
  decimals int not null default 2 check (decimals between 0 and 4),
  active boolean not null default true
);

create table if not exists public.countries (
  code text primary key check (length(code) = 2),
  name text not null,
  dial_code text,
  currency_code text references public.currencies(code),
  active boolean not null default true,
  sort_order int not null default 0
);

create table if not exists public.exchange_rates (
  id bigserial primary key,
  base_code text not null references public.currencies(code),
  quote_code text not null references public.currencies(code),
  rate numeric(20,10) not null check (rate > 0),
  source text,
  fetched_at timestamptz not null default now(),
  unique (base_code, quote_code)
);

-- ----------------------------------------------------------------------------
-- Usuários e perfil
-- ----------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text not null default '',
  account_type text not null default 'personal' check (account_type in ('personal','business')),
  bio text,
  phone text,
  avatar_url text,
  country_code text references public.countries(code),
  city text,
  region text,
  language text not null default 'pt' check (language in ('pt','en','es')),
  currency text not null default 'USD' check (length(currency) = 3),
  status text not null default 'active' check (status in ('active','suspended','deleted')),
  is_verified boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_roles (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('user','seller','moderator','editor','admin')),
  granted_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);

create table if not exists public.user_addresses (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  label text,
  recipient_name text,
  line1 text not null,
  line2 text,
  city text,
  region text,
  postal_code text,
  country_code text references public.countries(code),
  phone text,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idx_user_addresses_user on public.user_addresses(user_id);

create table if not exists public.user_preferences (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  notify_messages boolean not null default true,
  notify_listings boolean not null default true,
  notify_marketing boolean not null default false,
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Categorias e atributos
-- ----------------------------------------------------------------------------
create table if not exists public.categories (
  id bigserial primary key,
  slug text not null unique,
  name jsonb not null default '{}'::jsonb,          -- {pt,en,es}
  description jsonb not null default '{}'::jsonb,
  icon text,
  listing_type text not null default 'item' check (listing_type in ('item','service','job','property','vehicle','event')),
  sort_order int not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.subcategories (
  id bigserial primary key,
  category_id bigint not null references public.categories(id) on delete cascade,
  slug text not null,
  name jsonb not null default '{}'::jsonb,
  filter_schema jsonb not null default '[]'::jsonb,  -- [{key,label:{pt,en,es},type:'text|number|select|boolean',options:[]}]
  sort_order int not null default 0,
  active boolean not null default true,
  unique (category_id, slug)
);

-- ----------------------------------------------------------------------------
-- Classificados
-- ----------------------------------------------------------------------------
create table if not exists public.listings (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  category_id bigint not null references public.categories(id),
  subcategory_id bigint references public.subcategories(id),
  title text not null check (length(title) between 3 and 160),
  slug text not null,
  description text not null check (length(description) between 10 and 10000),
  listing_type text not null default 'item' check (listing_type in ('item','service','job','property','vehicle','event')),
  condition text not null default 'used' check (condition in ('new','used','refurbished','na')),
  price numeric(14,2) not null check (price >= 0),
  currency text not null default 'USD' check (length(currency) = 3),
  negotiable boolean not null default false,
  country_code text references public.countries(code),
  city text,
  region text,
  status text not null default 'pending_review'
    check (status in ('draft','pending_review','active','paused','sold','expired','rejected','archived')),
  rejection_reason text,
  featured boolean not null default false,
  featured_until timestamptz,
  views_count int not null default 0,
  favorites_count int not null default 0,
  published_at timestamptz,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_listings_status_published on public.listings(status, published_at desc);
create index if not exists idx_listings_user on public.listings(user_id);
create index if not exists idx_listings_category on public.listings(category_id, subcategory_id);
create index if not exists idx_listings_country on public.listings(country_code);
create index if not exists idx_listings_price on public.listings(price);
create index if not exists idx_listings_title_trgm on public.listings using gin (lower(title) gin_trgm_ops);
create unique index if not exists idx_listings_slug on public.listings(slug);

create table if not exists public.listing_images (
  id bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  storage_path text not null,
  alt text,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists idx_listing_images_listing on public.listing_images(listing_id, sort_order);

create table if not exists public.listing_attributes (
  id bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  attribute_key text not null,
  attribute_value text not null,
  unique (listing_id, attribute_key)
);

create table if not exists public.listing_favorites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  listing_id bigint not null references public.listings(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, listing_id)
);
create index if not exists idx_favorites_user on public.listing_favorites(user_id, created_at desc);

create table if not exists public.listing_views (
  id bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete set null,
  session_id text,
  viewed_at timestamptz not null default now()
);
create index if not exists idx_listing_views_listing on public.listing_views(listing_id, viewed_at desc);
create index if not exists idx_listing_views_user on public.listing_views(user_id, viewed_at desc);

create table if not exists public.listing_reports (
  id bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  reporter_id uuid references public.profiles(id) on delete set null,
  reason text not null check (reason in ('prohibited','fraud','spam','wrong_category','offensive','counterfeit','other')),
  details text,
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  resolved_by uuid references public.profiles(id) on delete set null,
  resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_listing_reports_status on public.listing_reports(status, created_at);

create table if not exists public.listing_reviews (
  id bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  reviewer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid references public.profiles(id) on delete set null,
  rating int not null check (rating between 1 and 5),
  comment text,
  status text not null default 'pending' check (status in ('pending','published','rejected')),
  created_at timestamptz not null default now(),
  unique (listing_id, reviewer_id)
);

-- ----------------------------------------------------------------------------
-- Publicidade
-- ----------------------------------------------------------------------------
create table if not exists public.advertisers (
  id bigserial primary key,
  user_id uuid not null unique references public.profiles(id) on delete cascade,
  company_name text not null,
  legal_id text,
  billing_email text,
  country_code text references public.countries(code),
  status text not null default 'pending' check (status in ('pending','active','suspended')),
  created_at timestamptz not null default now()
);

create table if not exists public.ad_placements (
  id bigserial primary key,
  slug text not null unique,
  name text not null,
  format text not null default 'banner' check (format in ('banner','native','sidebar','in_feed','interstitial')),
  width int,
  height int,
  base_cpm numeric(12,4) not null default 0,
  active boolean not null default true
);

create table if not exists public.ad_campaigns (
  id bigint generated always as identity primary key,
  advertiser_id bigint not null references public.advertisers(id) on delete cascade,
  created_by uuid references public.profiles(id) on delete set null,
  name text not null,
  objective text not null default 'impressions' check (objective in ('impressions','clicks','conversions')),
  pricing_model text not null default 'cpm' check (pricing_model in ('cpm','cpc','flat')),
  budget numeric(14,2) not null check (budget > 0),
  spent numeric(14,2) not null default 0,
  daily_budget numeric(14,2),
  start_date date not null,
  end_date date,
  status text not null default 'draft'
    check (status in ('draft','pending_review','active','paused','rejected','completed','exhausted')),
  targeting jsonb not null default '{}'::jsonb,
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_ad_campaigns_advertiser on public.ad_campaigns(advertiser_id);
create index if not exists idx_ad_campaigns_status on public.ad_campaigns(status, start_date, end_date);

create table if not exists public.ad_creatives (
  id bigserial primary key,
  campaign_id bigint not null references public.ad_campaigns(id) on delete cascade,
  placement_id bigint references public.ad_placements(id) on delete set null,
  title text not null,
  body text,
  image_path text,
  destination_url text not null check (destination_url ~* '^https://'),
  cta_label text,
  status text not null default 'draft' check (status in ('draft','pending_review','approved','rejected')),
  created_at timestamptz not null default now()
);
create index if not exists idx_ad_creatives_campaign on public.ad_creatives(campaign_id);

create table if not exists public.ad_impressions (
  id bigserial primary key,
  creative_id bigint not null references public.ad_creatives(id) on delete cascade,
  campaign_id bigint not null references public.ad_campaigns(id) on delete cascade,
  placement_id bigint references public.ad_placements(id) on delete set null,
  user_id uuid references public.profiles(id) on delete set null,
  session_id text,
  cost numeric(12,6) not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists idx_ad_impressions_campaign on public.ad_impressions(campaign_id, created_at);

create table if not exists public.ad_clicks (
  id bigserial primary key,
  creative_id bigint not null references public.ad_creatives(id) on delete cascade,
  campaign_id bigint not null references public.ad_campaigns(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete set null,
  session_id text,
  cost numeric(12,6) not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists idx_ad_clicks_campaign on public.ad_clicks(campaign_id, created_at);

create table if not exists public.sponsored_listings (
  id bigserial primary key,
  listing_id bigint not null references public.listings(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  campaign_id bigint references public.ad_campaigns(id) on delete set null,
  start_at timestamptz not null default now(),
  end_at timestamptz not null,
  status text not null default 'pending' check (status in ('pending','active','expired','cancelled')),
  created_at timestamptz not null default now()
);
create index if not exists idx_sponsored_listings_active on public.sponsored_listings(status, start_at, end_at);

-- ----------------------------------------------------------------------------
-- Assinaturas e pagamentos
-- ----------------------------------------------------------------------------
create table if not exists public.subscription_plans (
  id bigserial primary key,
  slug text not null unique,
  name jsonb not null default '{}'::jsonb,
  description jsonb not null default '{}'::jsonb,
  audience text not null default 'seller' check (audience in ('seller','business')),
  price_monthly numeric(14,2) not null check (price_monthly >= 0),
  price_yearly numeric(14,2) check (price_yearly >= 0),
  currency text not null default 'USD' check (length(currency) = 3),
  listing_limit int,
  featured_credits int not null default 0,
  features jsonb not null default '[]'::jsonb,
  active boolean not null default true,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.subscriptions (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  plan_id bigint not null references public.subscription_plans(id),
  status text not null default 'pending' check (status in ('pending','active','past_due','cancelled','expired')),
  billing_cycle text not null default 'monthly' check (billing_cycle in ('monthly','yearly')),
  current_period_start timestamptz,
  current_period_end timestamptz,
  cancel_at_period_end boolean not null default false,
  provider text,
  provider_subscription_id text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists idx_subscriptions_user on public.subscriptions(user_id);

create table if not exists public.payment_transactions (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  subscription_id bigint references public.subscriptions(id) on delete set null,
  campaign_id bigint references public.ad_campaigns(id) on delete set null,
  amount numeric(14,2) not null,
  currency text not null check (length(currency) = 3),
  status text not null default 'pending' check (status in ('pending','paid','failed','refunded')),
  provider text,
  provider_ref text,
  description text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists idx_payment_transactions_provider_ref on public.payment_transactions(provider, provider_ref) where provider_ref is not null;

create table if not exists public.payment_webhooks (
  id bigserial primary key,
  provider text not null,
  event_id text not null,
  event_type text,
  payload jsonb not null,
  signature_valid boolean not null default false,
  status text not null default 'received' check (status in ('received','processed','ignored','error')),
  error text,
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  unique (provider, event_id)
);

create table if not exists public.invoices (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  subscription_id bigint references public.subscriptions(id) on delete set null,
  transaction_id bigint references public.payment_transactions(id) on delete set null,
  number text not null unique,
  amount numeric(14,2) not null,
  tax numeric(14,2) not null default 0,
  currency text not null check (length(currency) = 3),
  status text not null default 'draft' check (status in ('draft','open','paid','void')),
  billing_details jsonb not null default '{}'::jsonb,
  issued_at timestamptz not null default now(),
  paid_at timestamptz
);

-- ----------------------------------------------------------------------------
-- Comunicação, suporte e conteúdo
-- ----------------------------------------------------------------------------
create table if not exists public.conversations (
  id bigint generated always as identity primary key,
  listing_id bigint references public.listings(id) on delete set null,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  seller_id uuid not null references public.profiles(id) on delete cascade,
  last_message_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  check (buyer_id <> seller_id),
  unique (listing_id, buyer_id, seller_id)
);
create index if not exists idx_conversations_buyer on public.conversations(buyer_id, last_message_at desc);
create index if not exists idx_conversations_seller on public.conversations(seller_id, last_message_at desc);

create table if not exists public.messages (
  id bigserial primary key,
  conversation_id bigint not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (length(body) between 1 and 4000),
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_messages_conversation on public.messages(conversation_id, created_at);

create table if not exists public.notifications (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  type text not null,
  title text not null,
  body text,
  link text,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_notifications_user on public.notifications(user_id, read_at, created_at desc);

create table if not exists public.support_tickets (
  id bigint generated always as identity primary key,
  user_id uuid references public.profiles(id) on delete set null,
  email text,
  subject text not null,
  category text not null default 'general' check (category in ('general','account','listing','billing','ads','security','other')),
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  status text not null default 'open' check (status in ('open','pending','resolved','closed')),
  assigned_to uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.support_replies (
  id bigserial primary key,
  ticket_id bigint not null references public.support_tickets(id) on delete cascade,
  author_id uuid references public.profiles(id) on delete set null,
  author_role text not null default 'user' check (author_role in ('user','staff')),
  body text not null check (length(body) between 1 and 8000),
  created_at timestamptz not null default now()
);

create table if not exists public.article_categories (
  id bigserial primary key,
  slug text not null unique,
  name jsonb not null default '{}'::jsonb,
  sort_order int not null default 0
);

create table if not exists public.articles (
  id bigint generated always as identity primary key,
  author_id uuid references public.profiles(id) on delete set null,
  category_id bigint references public.article_categories(id) on delete set null,
  slug text not null unique,
  cover_path text,
  status text not null default 'draft' check (status in ('draft','pending_review','published','archived')),
  published_at timestamptz,
  views_count int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.article_translations (
  id bigserial primary key,
  article_id bigint not null references public.articles(id) on delete cascade,
  language text not null check (language in ('pt','en','es')),
  title text not null,
  excerpt text,
  content text not null,
  seo_title text,
  seo_description text,
  unique (article_id, language)
);
create index if not exists idx_article_translations_lang on public.article_translations(language);

create table if not exists public.admin_audit_logs (
  id bigserial primary key,
  actor_id uuid references public.profiles(id) on delete set null,
  action text not null,
  entity_type text,
  entity_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_admin_audit_logs_created on public.admin_audit_logs(created_at desc);

create table if not exists public.moderation_queue (
  id bigserial primary key,
  entity_type text not null check (entity_type in ('listing','review','article','campaign','user','report')),
  entity_id text not null,
  reason text,
  priority text not null default 'normal' check (priority in ('low','normal','high','urgent')),
  status text not null default 'open' check (status in ('open','in_review','resolved','dismissed')),
  assigned_to uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (entity_type, entity_id)
);

create table if not exists public.moderation_actions (
  id bigserial primary key,
  queue_id bigint references public.moderation_queue(id) on delete set null,
  entity_type text not null,
  entity_id text not null,
  action text not null check (action in ('approve','reject','hide','delete','suspend','dismiss','feature','unfeature')),
  reason text,
  actor_id uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- Funções auxiliares (security definer) — evitam recursão de RLS
-- ----------------------------------------------------------------------------
create or replace function public.has_role(p_role text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = auth.uid() and role = p_role);
$$;

create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = auth.uid() and role in ('moderator','editor','admin'));
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.user_roles where user_id = auth.uid() and role = 'admin');
$$;

create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ----------------------------------------------------------------------------
-- Trigger: novo usuário do Auth → profile + papel "user"
-- ----------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, display_name, account_type, language, currency, country_code)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'display_name', split_part(coalesce(new.email,''), '@', 1)),
    coalesce(nullif(new.raw_user_meta_data->>'account_type',''), 'personal'),
    coalesce(nullif(new.raw_user_meta_data->>'language',''), 'pt'),
    coalesce(nullif(new.raw_user_meta_data->>'currency',''), 'USD'),
    nullif(new.raw_user_meta_data->>'country_code','')
  )
  on conflict (id) do nothing;
  insert into public.user_roles (user_id, role) values (new.id, 'user') on conflict do nothing;
  insert into public.user_preferences (user_id) values (new.id) on conflict do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ----------------------------------------------------------------------------
-- Trigger: guarda de classificado (status, destaque e contadores)
-- Usuários só podem enviar rascunho ou pedir análise; aprovação é da moderação.
-- ----------------------------------------------------------------------------
create or replace function public.enforce_listing_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claim.role', true) = 'service_role' then
    return new;
  end if;
  if tg_op = 'INSERT' then
    if not public.is_staff() then
      if new.status not in ('draft','pending_review') then
        new.status := 'pending_review';
      end if;
      new.featured := false;
      new.featured_until := null;
      new.views_count := 0;
      new.favorites_count := 0;
      new.rejection_reason := null;
    end if;
    if new.status = 'pending_review' then
      insert into public.moderation_queue (entity_type, entity_id, reason, priority)
      values ('listing', new.id::text, 'new_listing', 'normal')
      on conflict (entity_type, entity_id) do nothing;
    end if;
  elsif tg_op = 'UPDATE' then
    if not public.is_staff() then
      -- O vendedor não pode aprovar a si próprio nem alterar destaque/contadores
      if new.status = 'active' and old.status not in ('active','paused','sold') then
        new.status := 'pending_review';
      end if;
      if new.status = 'rejected' then
        new.status := old.status;
      end if;
      new.featured := old.featured;
      new.featured_until := old.featured_until;
      new.views_count := old.views_count;
      new.favorites_count := old.favorites_count;
      new.rejection_reason := old.rejection_reason;
      if new.status = 'active' and old.status = 'active' then
        new.status := 'pending_review';
        insert into public.moderation_queue (entity_type, entity_id, reason, priority)
        values ('listing', new.id::text, 'listing_edited', 'normal')
        on conflict (entity_type, entity_id) do update set status = 'open', updated_at = now();
      end if;
    end if;
    if new.status = 'active' and old.status <> 'active' then
      new.published_at := coalesce(new.published_at, now());
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists listings_guard on public.listings;
create trigger listings_guard before insert or update on public.listings
  for each row execute function public.enforce_listing_guard();

-- ----------------------------------------------------------------------------
-- Triggers de updated_at
-- ----------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['profiles','listings','user_preferences','ad_campaigns','subscriptions','payment_transactions','support_tickets','articles','moderation_queue']
  loop
    execute format('drop trigger if exists set_updated_at_%1$s on public.%1$s', t);
    execute format('create trigger set_updated_at_%1$s before update on public.%1$s for each row execute function public.set_updated_at()', t);
  end loop;
end $$;

-- ----------------------------------------------------------------------------
-- Contadores: favoritos, visualizações e conversas
-- ----------------------------------------------------------------------------
create or replace function public.on_favorite_change()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    update public.listings set favorites_count = favorites_count + 1 where id = new.listing_id;
  elsif tg_op = 'DELETE' then
    update public.listings set favorites_count = greatest(favorites_count - 1, 0) where id = old.listing_id;
  end if;
  return null;
end;
$$;
drop trigger if exists trg_favorite_change on public.listing_favorites;
create trigger trg_favorite_change after insert or delete on public.listing_favorites
  for each row execute function public.on_favorite_change();

-- Visualizações: função RPC (dona com security definer) evita exigir permissão de update pública
create or replace function public.record_listing_view(p_listing bigint, p_session text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_status text; v_uid uuid := auth.uid();
begin
  select status into v_status from public.listings where id = p_listing;
  if v_status is null or v_status not in ('active','sold') then return; end if;
  -- deduplicação simples: 1 visualização por sessão/usuário a cada 30 minutos
  if exists (
    select 1 from public.listing_views
    where listing_id = p_listing
      and viewed_at > now() - interval '30 minutes'
      and ((v_uid is not null and user_id = v_uid) or (v_uid is null and session_id is not distinct from p_session))
  ) then
    return;
  end if;
  insert into public.listing_views (listing_id, user_id, session_id) values (p_listing, v_uid, p_session);
  update public.listings set views_count = views_count + 1 where id = p_listing;
end;
$$;

create or replace function public.on_message_insert()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_buyer uuid; v_seller uuid;
begin
  update public.conversations set last_message_at = now() where id = new.conversation_id
  returning buyer_id, seller_id into v_buyer, v_seller;
  insert into public.notifications (user_id, type, title, body, link)
  select case when new.sender_id = v_buyer then v_seller else v_buyer end,
         'message', 'Nova mensagem', left(new.body, 140), '/messages?c=' || new.conversation_id;
  return new;
end;
$$;
drop trigger if exists trg_message_insert on public.messages;
create trigger trg_message_insert after insert on public.messages
  for each row execute function public.on_message_insert();

-- ----------------------------------------------------------------------------
-- Publicidade: entrega e eventos (security definer para respeitar RLS de campanhas)
-- ----------------------------------------------------------------------------
create or replace function public.ad_serve(p_placement text, p_limit int default 1)
returns table (creative_id bigint, campaign_id bigint, title text, body text, image_path text, destination_url text, cta_label text)
language sql stable security definer set search_path = public as $$
  select c.id, c.campaign_id, c.title, c.body, c.image_path, c.destination_url, c.cta_label
  from public.ad_creatives c
  join public.ad_campaigns k on k.id = c.campaign_id
  join public.ad_placements p on p.id = c.placement_id
  join public.advertisers a on a.id = k.advertiser_id
  where p.slug = p_placement and p.active
    and c.status = 'approved'
    and k.status = 'active'
    and a.status = 'active'
    and current_date >= k.start_date
    and (k.end_date is null or current_date <= k.end_date)
    and k.spent < k.budget
  order by random()
  limit greatest(1, least(coalesce(p_limit,1), 5));
$$;

create or replace function public.ad_impression(p_creative bigint, p_session text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_campaign bigint; v_model text; v_cpm numeric; v_placement bigint; v_cost numeric; v_budget numeric; v_spent numeric;
begin
  select c.campaign_id, k.pricing_model, k.budget, k.spent, c.placement_id,
         coalesce(p.base_cpm, 0)
    into v_campaign, v_model, v_budget, v_spent, v_placement, v_cpm
  from public.ad_creatives c
  join public.ad_campaigns k on k.id = c.campaign_id
  left join public.ad_placements p on p.id = c.placement_id
  where c.id = p_creative and c.status = 'approved' and k.status = 'active';
  if v_campaign is null then return; end if;
  if v_spent >= v_budget then update public.ad_campaigns set status = 'exhausted' where id = v_campaign; return; end if;
  v_cost := case when v_model = 'cpm' then v_cpm / 1000 else 0 end;
  -- evita inflagem: apenas 1 impressão paga por sessão/creative a cada 10 minutos
  if exists (
    select 1 from public.ad_impressions
    where creative_id = p_creative and created_at > now() - interval '10 minutes'
      and session_id is not distinct from p_session
  ) then
    v_cost := 0;
  end if;
  insert into public.ad_impressions (creative_id, campaign_id, placement_id, user_id, session_id, cost)
  values (p_creative, v_campaign, v_placement, auth.uid(), p_session, v_cost);
  if v_cost > 0 then
    update public.ad_campaigns set spent = spent + v_cost,
      status = case when spent + v_cost >= budget then 'exhausted' else status end
    where id = v_campaign;
  end if;
end;
$$;

create or replace function public.ad_click(p_creative bigint, p_session text default null)
returns text language plpgsql security definer set search_path = public as $$
declare v_campaign bigint; v_model text; v_cpc numeric; v_cost numeric; v_budget numeric; v_spent numeric; v_url text;
begin
  select c.campaign_id, k.pricing_model, k.budget, k.spent, c.destination_url,
         coalesce(nullif(k.targeting->>'cpc','')::numeric, 0)
    into v_campaign, v_model, v_budget, v_spent, v_url, v_cpc
  from public.ad_creatives c join public.ad_campaigns k on k.id = c.campaign_id
  where c.id = p_creative and c.status = 'approved' and k.status = 'active';
  if v_campaign is null then return null; end if;
  v_cost := case when v_model = 'cpc' then v_cpc else 0 end;
  insert into public.ad_clicks (creative_id, campaign_id, user_id, session_id, cost)
  values (p_creative, v_campaign, auth.uid(), p_session, v_cost);
  if v_cost > 0 then
    update public.ad_campaigns set spent = spent + v_cost,
      status = case when spent + v_cost >= budget then 'exhausted' else status end
    where id = v_campaign;
  end if;
  return v_url;
end;
$$;

-- ----------------------------------------------------------------------------
-- Storage: bucket público de imagens
-- ----------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('listings', 'listings', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('article-media', 'article-media', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('ad-creatives', 'ad-creatives', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

-- ----------------------------------------------------------------------------
-- RPC para operações administrativas com registro de auditoria
-- ----------------------------------------------------------------------------
create or replace function public.moderation_apply(p_entity_type text, p_entity_id text, p_action text, p_reason text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_actor uuid := auth.uid(); v_queue bigint;
begin
  if not public.is_staff() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_entity_type = 'listing' then
    if p_action = 'approve' then
      update public.listings set status = 'active', published_at = coalesce(published_at, now()), rejection_reason = null where id = p_entity_id::bigint;
    elsif p_action = 'reject' then
      update public.listings set status = 'rejected', rejection_reason = p_reason where id = p_entity_id::bigint;
    elsif p_action = 'feature' then
      update public.listings set featured = true, featured_until = now() + interval '30 days' where id = p_entity_id::bigint;
    elsif p_action = 'unfeature' then
      update public.listings set featured = false, featured_until = null where id = p_entity_id::bigint;
    elsif p_action = 'hide' then
      update public.listings set status = 'paused' where id = p_entity_id::bigint;
    elsif p_action = 'delete' then
      update public.listings set status = 'archived' where id = p_entity_id::bigint;
    end if;
  elsif p_entity_type = 'review' then
    if p_action = 'approve' then update public.listing_reviews set status = 'published' where id = p_entity_id::bigint;
    elsif p_action = 'reject' then update public.listing_reviews set status = 'rejected' where id = p_entity_id::bigint;
    end if;
  elsif p_entity_type = 'report' then
    if p_action = 'dismiss' then update public.listing_reports set status = 'dismissed', resolved_by = v_actor, resolved_at = now() where id = p_entity_id::bigint;
    else update public.listing_reports set status = 'resolved', resolved_by = v_actor, resolved_at = now() where id = p_entity_id::bigint;
    end if;
  elsif p_entity_type = 'article' then
    if p_action = 'approve' then update public.articles set status = 'published', published_at = coalesce(published_at, now()) where id = p_entity_id::bigint;
    elsif p_action = 'reject' then update public.articles set status = 'draft' where id = p_entity_id::bigint;
    elsif p_action = 'delete' then update public.articles set status = 'archived' where id = p_entity_id::bigint;
    end if;
  elsif p_entity_type = 'campaign' then
    if p_action = 'approve' then
      update public.ad_campaigns set status = 'active', rejection_reason = null where id = p_entity_id::bigint;
      update public.ad_creatives set status = 'approved' where campaign_id = p_entity_id::bigint and status = 'pending_review';
    elsif p_action = 'reject' then
      update public.ad_campaigns set status = 'rejected', rejection_reason = p_reason where id = p_entity_id::bigint;
    elsif p_action = 'feature' then
      update public.ad_campaigns set status = 'paused' where id = p_entity_id::bigint;
    end if;
  elsif p_entity_type = 'user' then
    if p_action = 'suspend' then update public.profiles set status = 'suspended' where id = p_entity_id::uuid;
    elsif p_action = 'approve' then update public.profiles set status = 'active' where id = p_entity_id::uuid;
    end if;
  end if;
  select id into v_queue from public.moderation_queue where entity_type = p_entity_type and entity_id = p_entity_id;
  if v_queue is not null then
    update public.moderation_queue
      set status = case when p_action in ('reject','dismiss','delete','hide','suspend') then 'dismissed' else 'resolved' end,
          assigned_to = v_actor, updated_at = now()
      where id = v_queue;
  end if;
  insert into public.moderation_actions (queue_id, entity_type, entity_id, action, reason, actor_id)
    values (v_queue, p_entity_type, p_entity_id, p_action, p_reason, v_actor);
  insert into public.admin_audit_logs (actor_id, action, entity_type, entity_id, metadata)
    values (v_actor, 'moderation:' || p_action, p_entity_type, p_entity_id, jsonb_build_object('reason', p_reason));
end;
$$;
