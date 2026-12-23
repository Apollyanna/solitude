-- ============================================================================
-- 002_rls.sql — Row Level Security, permissões e guardas de coluna
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Helpers (security definer) usados pelas políticas
-- ----------------------------------------------------------------------------
create or replace function public.listing_is_visible(p_listing bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.listings l
    where l.id = p_listing
      and (l.status in ('active','sold') or l.user_id = auth.uid() or public.is_staff())
  );
$$;

create or replace function public.listing_owned_by_me(p_listing bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.listings l where l.id = p_listing and l.user_id = auth.uid());
$$;

create or replace function public.conversation_participant(p_conversation bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversations c
    where c.id = p_conversation and (c.buyer_id = auth.uid() or c.seller_id = auth.uid())
  );
$$;

create or replace function public.advertiser_owner(p_advertiser bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.advertisers a where a.id = p_advertiser and a.user_id = auth.uid());
$$;

create or replace function public.campaign_owner(p_campaign bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.ad_campaigns k
    join public.advertisers a on a.id = k.advertiser_id
    where k.id = p_campaign and a.user_id = auth.uid()
  );
$$;

create or replace function public.article_is_public(p_article bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.articles a where a.id = p_article and a.status = 'published');
$$;

-- ----------------------------------------------------------------------------
-- Guardas de coluna (RLS não restringe colunas; triggers restringem)
-- ----------------------------------------------------------------------------
create or replace function public.guard_profile()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claim.role', true) = 'service_role' then return new; end if;
  if not public.is_staff() then
    new.status := old.status;
    new.is_verified := old.is_verified;
    new.email := old.email;
  end if;
  return new;
end;
$$;
drop trigger if exists profiles_guard on public.profiles;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.guard_profile();

create or replace function public.guard_campaign()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claim.role', true) = 'service_role' then return new; end if;
  if public.is_staff() then return new; end if;
  if tg_op = 'INSERT' then
    if new.status not in ('draft','pending_review') then new.status := 'pending_review'; end if;
    new.spent := 0;
    new.rejection_reason := null;
  elsif tg_op = 'UPDATE' then
    new.status := case
      when old.status = 'draft' and new.status in ('draft','pending_review') then new.status
      when old.status = 'pending_review' and new.status = 'draft' then 'draft'
      when old.status = 'active' and new.status = 'paused' then 'paused'
      when old.status = 'paused' and new.status = 'active' then 'active'
      when new.status = old.status then old.status
      else old.status end;
    new.spent := old.spent;
    new.rejection_reason := old.rejection_reason;
    new.advertiser_id := old.advertiser_id;
  end if;
  return new;
end;
$$;
drop trigger if exists ad_campaigns_guard on public.ad_campaigns;
create trigger ad_campaigns_guard before insert or update on public.ad_campaigns
  for each row execute function public.guard_campaign();

create or replace function public.guard_creative()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claim.role', true) = 'service_role' then return new; end if;
  if public.is_staff() then return new; end if;
  if tg_op = 'INSERT' then
    if new.status <> 'draft' then new.status := 'pending_review'; end if;
  elsif tg_op = 'UPDATE' then
    new.status := case when old.status in ('draft','pending_review') and new.status in ('draft','pending_review')
                       then new.status else old.status end;
  end if;
  return new;
end;
$$;
drop trigger if exists ad_creatives_guard on public.ad_creatives;
create trigger ad_creatives_guard before insert or update on public.ad_creatives
  for each row execute function public.guard_creative();

create or replace function public.guard_advertiser()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claim.role', true) = 'service_role' then return new; end if;
  if not public.is_staff() then new.status := old.status; end if;
  return new;
end;
$$;
drop trigger if exists advertisers_guard on public.advertisers;
create trigger advertisers_guard before update on public.advertisers
  for each row execute function public.guard_advertiser();

-- Enfileira denúncias na fila de moderação
create or replace function public.on_report_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.moderation_queue (entity_type, entity_id, reason, priority)
  values ('report', new.id::text, new.reason, case when new.reason in ('fraud','counterfeit','prohibited') then 'high' else 'normal' end)
  on conflict (entity_type, entity_id) do nothing;
  return new;
end;
$$;
drop trigger if exists trg_report_insert on public.listing_reports;
create trigger trg_report_insert after insert on public.listing_reports
  for each row execute function public.on_report_insert();

-- ----------------------------------------------------------------------------
-- Ativa RLS em todas as tabelas
-- ----------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array[
    'languages','currencies','countries','exchange_rates','profiles','user_roles','user_addresses','user_preferences',
    'categories','subcategories','listings','listing_images','listing_attributes','listing_favorites','listing_views',
    'listing_reports','listing_reviews','advertisers','ad_placements','ad_campaigns','ad_creatives','ad_impressions',
    'ad_clicks','sponsored_listings','subscription_plans','subscriptions','payment_transactions','payment_webhooks',
    'invoices','conversations','messages','notifications','support_tickets','support_replies','article_categories',
    'articles','article_translations','admin_audit_logs','moderation_queue','moderation_actions'
  ]
  loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant select on all tables in schema public to anon;
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to authenticated, anon, service_role;

-- ----------------------------------------------------------------------------
-- Tabelas de referência: leitura pública, escrita administrativa
-- ----------------------------------------------------------------------------
do $$
declare t text;
begin
  foreach t in array array['languages','currencies','countries','exchange_rates','categories','subcategories','ad_placements','subscription_plans','article_categories']
  loop
    execute format('drop policy if exists "ref_public_select" on public.%I', t);
    execute format('create policy "ref_public_select" on public.%I for select using (true)', t);
    execute format('drop policy if exists "ref_admin_write" on public.%I', t);
    execute format('create policy "ref_admin_write" on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())', t);
  end loop;
end $$;

-- ----------------------------------------------------------------------------
-- Perfis
-- ----------------------------------------------------------------------------
drop policy if exists "profiles_select_own_or_staff" on public.profiles;
create policy "profiles_select_own_or_staff" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_staff());

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "profiles_admin_all" on public.profiles;
create policy "profiles_admin_all" on public.profiles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- Perfil público mínimo (sem e-mail/telefone) exposto por view security definer
drop policy if exists "public_profiles_read" on public.profiles;
drop view if exists public.public_profiles;
create view public.public_profiles with (security_barrier = true) as
  select id, display_name, account_type, bio, avatar_url, country_code, city, region, is_verified, status, created_at
  from public.profiles where status = 'active';
grant select on public.public_profiles to anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- Papéis
-- ----------------------------------------------------------------------------
drop policy if exists "user_roles_select" on public.user_roles;
create policy "user_roles_select" on public.user_roles for select to authenticated
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "user_roles_admin" on public.user_roles;
create policy "user_roles_admin" on public.user_roles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- ----------------------------------------------------------------------------
-- Endereços e preferências
-- ----------------------------------------------------------------------------
drop policy if exists "addresses_own" on public.user_addresses;
create policy "addresses_own" on public.user_addresses for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "preferences_own" on public.user_preferences;
create policy "preferences_own" on public.user_preferences for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- Classificados
-- ----------------------------------------------------------------------------
drop policy if exists "listings_select" on public.listings;
create policy "listings_select" on public.listings for select
  using (status in ('active','sold') or user_id = auth.uid() or public.is_staff());

drop policy if exists "listings_insert_own" on public.listings;
create policy "listings_insert_own" on public.listings for insert to authenticated
  with check (user_id = auth.uid() and status in ('draft','pending_review') and not featured);

drop policy if exists "listings_update_own_or_staff" on public.listings;
create policy "listings_update_own_or_staff" on public.listings for update to authenticated
  using (user_id = auth.uid() or public.is_staff())
  with check (user_id = auth.uid() or public.is_staff());

drop policy if exists "listings_delete" on public.listings;
create policy "listings_delete" on public.listings for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- Imagens e atributos seguem a visibilidade do anúncio
drop policy if exists "listing_images_select" on public.listing_images;
create policy "listing_images_select" on public.listing_images for select
  using (public.listing_is_visible(listing_id));

drop policy if exists "listing_images_write_own" on public.listing_images;
create policy "listing_images_write_own" on public.listing_images for all to authenticated
  using (public.listing_owned_by_me(listing_id)) with check (public.listing_owned_by_me(listing_id));

drop policy if exists "listing_attributes_select" on public.listing_attributes;
create policy "listing_attributes_select" on public.listing_attributes for select
  using (public.listing_is_visible(listing_id));

drop policy if exists "listing_attributes_write_own" on public.listing_attributes;
create policy "listing_attributes_write_own" on public.listing_attributes for all to authenticated
  using (public.listing_owned_by_me(listing_id)) with check (public.listing_owned_by_me(listing_id));

drop policy if exists "favorites_own" on public.listing_favorites;
create policy "favorites_own" on public.listing_favorites for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "listing_views_select" on public.listing_views;
create policy "listing_views_select" on public.listing_views for select to authenticated
  using (user_id = auth.uid() or public.listing_owned_by_me(listing_id) or public.is_staff());

-- Visualizações são registradas apenas pela RPC record_listing_view
revoke insert, update, delete on public.listing_views from anon, authenticated;

drop policy if exists "listing_reports_insert" on public.listing_reports;
create policy "listing_reports_insert" on public.listing_reports for insert to authenticated
  with check (reporter_id = auth.uid() and status = 'open');

drop policy if exists "listing_reports_select" on public.listing_reports;
create policy "listing_reports_select" on public.listing_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_staff());

drop policy if exists "listing_reports_staff_update" on public.listing_reports;
create policy "listing_reports_staff_update" on public.listing_reports for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

drop policy if exists "listing_reviews_select" on public.listing_reviews;
create policy "listing_reviews_select" on public.listing_reviews for select
  using (status = 'published' or reviewer_id = auth.uid() or seller_id = auth.uid() or public.is_staff());

drop policy if exists "listing_reviews_insert" on public.listing_reviews;
create policy "listing_reviews_insert" on public.listing_reviews for insert to authenticated
  with check (reviewer_id = auth.uid() and status = 'pending');

-- ----------------------------------------------------------------------------
-- Publicidade
-- ----------------------------------------------------------------------------
drop policy if exists "advertisers_select" on public.advertisers;
create policy "advertisers_select" on public.advertisers for select to authenticated
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "advertisers_insert_own" on public.advertisers;
create policy "advertisers_insert_own" on public.advertisers for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');

drop policy if exists "advertisers_update" on public.advertisers;
create policy "advertisers_update" on public.advertisers for update to authenticated
  using (user_id = auth.uid() or public.is_staff()) with check (user_id = auth.uid() or public.is_staff());

drop policy if exists "advertisers_admin_delete" on public.advertisers;
create policy "advertisers_admin_delete" on public.advertisers for delete to authenticated using (public.is_admin());

drop policy if exists "campaigns_select" on public.ad_campaigns;
create policy "campaigns_select" on public.ad_campaigns for select to authenticated
  using (public.advertiser_owner(advertiser_id) or public.is_staff());

drop policy if exists "campaigns_insert" on public.ad_campaigns;
create policy "campaigns_insert" on public.ad_campaigns for insert to authenticated
  with check (public.advertiser_owner(advertiser_id) and status in ('draft','pending_review') and spent = 0);

drop policy if exists "campaigns_update" on public.ad_campaigns;
create policy "campaigns_update" on public.ad_campaigns for update to authenticated
  using (public.advertiser_owner(advertiser_id) or public.is_staff())
  with check (public.advertiser_owner(advertiser_id) or public.is_staff());

drop policy if exists "creatives_select" on public.ad_creatives;
create policy "creatives_select" on public.ad_creatives for select to authenticated
  using (public.campaign_owner(campaign_id) or public.is_staff());

drop policy if exists "creatives_insert" on public.ad_creatives;
create policy "creatives_insert" on public.ad_creatives for insert to authenticated
  with check (public.campaign_owner(campaign_id) and status in ('draft','pending_review'));

drop policy if exists "creatives_update" on public.ad_creatives;
create policy "creatives_update" on public.ad_creatives for update to authenticated
  using (public.campaign_owner(campaign_id) or public.is_staff())
  with check (public.campaign_owner(campaign_id) or public.is_staff());

drop policy if exists "creatives_delete" on public.ad_creatives;
create policy "creatives_delete" on public.ad_creatives for delete to authenticated
  using (public.campaign_owner(campaign_id) or public.is_staff());

drop policy if exists "ad_impressions_select" on public.ad_impressions;
create policy "ad_impressions_select" on public.ad_impressions for select to authenticated
  using (public.campaign_owner(campaign_id) or public.is_staff());

drop policy if exists "ad_clicks_select" on public.ad_clicks;
create policy "ad_clicks_select" on public.ad_clicks for select to authenticated
  using (public.campaign_owner(campaign_id) or public.is_staff());

-- Eventos de anúncio só via RPC ad_impression / ad_click
revoke insert, update, delete on public.ad_impressions from anon, authenticated;
revoke insert, update, delete on public.ad_clicks from anon, authenticated;

drop policy if exists "sponsored_select" on public.sponsored_listings;
create policy "sponsored_select" on public.sponsored_listings for select
  using (status = 'active' or user_id = auth.uid() or public.is_staff());

drop policy if exists "sponsored_insert" on public.sponsored_listings;
create policy "sponsored_insert" on public.sponsored_listings for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending');

-- ----------------------------------------------------------------------------
-- Assinaturas, pagamentos, faturas e webhooks (escrita apenas via backend)
-- ----------------------------------------------------------------------------
drop policy if exists "subscriptions_select_own" on public.subscriptions;
create policy "subscriptions_select_own" on public.subscriptions for select to authenticated
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "transactions_select_own" on public.payment_transactions;
create policy "transactions_select_own" on public.payment_transactions for select to authenticated
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "invoices_select_own" on public.invoices;
create policy "invoices_select_own" on public.invoices for select to authenticated
  using (user_id = auth.uid() or public.is_staff());

revoke insert, update, delete on public.subscriptions, public.payment_transactions, public.invoices, public.payment_webhooks from anon, authenticated;

drop policy if exists "webhooks_admin_select" on public.payment_webhooks;
create policy "webhooks_admin_select" on public.payment_webhooks for select to authenticated using (public.is_admin());

-- ----------------------------------------------------------------------------
-- Mensagens
-- ----------------------------------------------------------------------------
drop policy if exists "conversations_select" on public.conversations;
create policy "conversations_select" on public.conversations for select to authenticated
  using (buyer_id = auth.uid() or seller_id = auth.uid() or public.is_staff());

drop policy if exists "conversations_insert" on public.conversations;
create policy "conversations_insert" on public.conversations for insert to authenticated
  with check (buyer_id = auth.uid() and seller_id <> auth.uid());

drop policy if exists "conversations_update" on public.conversations;
create policy "conversations_update" on public.conversations for update to authenticated
  using (buyer_id = auth.uid() or seller_id = auth.uid())
  with check (buyer_id = auth.uid() or seller_id = auth.uid());

drop policy if exists "messages_select" on public.messages;
create policy "messages_select" on public.messages for select to authenticated
  using (public.conversation_participant(conversation_id));

drop policy if exists "messages_insert" on public.messages;
create policy "messages_insert" on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.conversation_participant(conversation_id));

drop policy if exists "messages_update_read" on public.messages;
create policy "messages_update_read" on public.messages for update to authenticated
  using (public.conversation_participant(conversation_id))
  with check (public.conversation_participant(conversation_id));

-- ----------------------------------------------------------------------------
-- Notificações (geradas pelo sistema; leitura e marcação pelo usuário)
-- ----------------------------------------------------------------------------
drop policy if exists "notifications_own" on public.notifications;
create policy "notifications_own" on public.notifications for select to authenticated using (user_id = auth.uid());

drop policy if exists "notifications_update_own" on public.notifications;
create policy "notifications_update_own" on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

revoke insert, delete on public.notifications from anon, authenticated;

-- ----------------------------------------------------------------------------
-- Suporte
-- ----------------------------------------------------------------------------
drop policy if exists "tickets_select" on public.support_tickets;
create policy "tickets_select" on public.support_tickets for select to authenticated
  using (user_id = auth.uid() or public.is_staff());

drop policy if exists "tickets_insert" on public.support_tickets;
create policy "tickets_insert" on public.support_tickets for insert to authenticated
  with check (user_id = auth.uid() and status = 'open');

drop policy if exists "tickets_update" on public.support_tickets;
create policy "tickets_update" on public.support_tickets for update to authenticated
  using (user_id = auth.uid() or public.is_staff()) with check (user_id = auth.uid() or public.is_staff());

drop policy if exists "replies_select" on public.support_replies;
create policy "replies_select" on public.support_replies for select to authenticated
  using (public.is_staff() or exists (select 1 from public.support_tickets t where t.id = ticket_id and t.user_id = auth.uid()));

drop policy if exists "replies_insert" on public.support_replies;
create policy "replies_insert" on public.support_replies for insert to authenticated
  with check (author_id = auth.uid() and (public.is_staff() or author_role = 'user'));

-- ----------------------------------------------------------------------------
-- Editorial
-- ----------------------------------------------------------------------------
drop policy if exists "articles_select" on public.articles;
create policy "articles_select" on public.articles for select
  using (status = 'published' or public.is_staff());

drop policy if exists "articles_write_staff" on public.articles;
create policy "articles_write_staff" on public.articles for all to authenticated
  using (public.is_staff() and exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role in ('editor','admin')))
  with check (exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role in ('editor','admin')));

drop policy if exists "article_translations_select" on public.article_translations;
create policy "article_translations_select" on public.article_translations for select
  using (public.article_is_public(article_id) or public.is_staff());

drop policy if exists "article_translations_write" on public.article_translations for all to authenticated
  using (exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role in ('editor','admin')))
  with check (exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role in ('editor','admin')));

-- ----------------------------------------------------------------------------
-- Auditoria e moderação
-- ----------------------------------------------------------------------------
drop policy if exists "audit_select_staff" on public.admin_audit_logs;
create policy "audit_select_staff" on public.admin_audit_logs for select to authenticated using (public.is_staff());

drop policy if exists "audit_insert_staff" on public.admin_audit_logs;
create policy "audit_insert_staff" on public.admin_audit_logs for insert to authenticated
  with check (actor_id = auth.uid() and public.is_staff());

drop policy if exists "queue_staff" on public.moderation_queue;
create policy "queue_staff" on public.moderation_queue for all to authenticated
  using (public.is_staff()) with check (public.is_staff());

drop policy if exists "moderation_actions_staff" on public.moderation_actions;
create policy "moderation_actions_staff" on public.moderation_actions for select to authenticated using (public.is_staff());

drop policy if exists "moderation_actions_insert" on public.moderation_actions;
create policy "moderation_actions_insert" on public.moderation_actions for insert to authenticated
  with check (actor_id = auth.uid() and public.is_staff());

-- ----------------------------------------------------------------------------
-- Storage: leitura pública dos buckets; escrita apenas na pasta do próprio usuário
-- ----------------------------------------------------------------------------
do $$
declare b text;
begin
  foreach b in array array['listings','article-media','ad-creatives']
  loop
    execute format('drop policy if exists "storage_read_%1$s" on storage.objects', b);
    execute format('create policy "storage_read_%1$s" on storage.objects for select using (bucket_id = %1$L)', b);
  end loop;
end $$;

drop policy if exists "storage_upload_own" on storage.objects;
create policy "storage_upload_own" on storage.objects for insert to authenticated
  with check (
    bucket_id in ('listings','article-media','ad-creatives')
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "storage_update_own" on storage.objects;
create policy "storage_update_own" on storage.objects for update to authenticated
  using (bucket_id in ('listings','article-media','ad-creatives') and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id in ('listings','article-media','ad-creatives') and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "storage_delete_own" on storage.objects;
create policy "storage_delete_own" on storage.objects for delete to authenticated
  using (bucket_id in ('listings','article-media','ad-creatives') and (storage.foldername(name))[1] = auth.uid()::text);
