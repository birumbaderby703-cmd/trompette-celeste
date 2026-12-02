-- =====================================================================
-- TROMPETTE CÉLESTE APP — Phase 1 : schéma, sécurité (RLS), audit
-- À exécuter dans Supabase > SQL Editor (ou via `supabase db push`)
-- =====================================================================
create extension if not exists pgcrypto;

-- ---------- Types ----------
create type app_role      as enum ('admin','direction','dept_head','choriste');
create type voice_part    as enum ('soprano','alto','tenor','basse');
create type member_status as enum ('active','inactive','suspended','pending');
create type event_type    as enum ('repetition','concert','culte','reunion','priere','jeune','sortie','social','formation');
create type event_status  as enum ('planned','confirmed','cancelled','done');
create type attendance_status as enum ('present','late','absent','excused');
create type tx_direction  as enum ('income','expense');
create type tx_category   as enum ('monthly_due','concert_contribution','exceptional_contribution','penalty','donation','expense','other');
create type media_kind    as enum ('photo','video','poster','audio');

-- ---------- Départements ----------
create table departments (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  mission text,
  head_id uuid,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- ---------- Profils (1 ligne par compte auth) ----------
create table profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  member_code text unique not null default ('TC-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))),
  first_name text not null default '',
  last_name  text not null default '',
  phone text,
  email text,
  photo_path text,
  voice voice_part,
  function_title text,
  role app_role not null default 'choriste',
  is_treasurer boolean not null default false,
  status member_status not null default 'active',
  department_id uuid references departments(id) on delete set null,
  joined_at date not null default current_date,
  consent_data boolean not null default false,
  consent_media boolean not null default false,
  consent_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table departments add constraint departments_head_fk
  foreign key (head_id) references profiles(id) on delete set null;

-- ---------- Fonctions d'aide (SECURITY DEFINER, évite la récursion RLS) ----------
create or replace function public.current_app_role() returns app_role
language sql stable security definer set search_path = public as $$
  select role from profiles where id = auth.uid() and status = 'active'
$$;
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.current_app_role() = 'admin', false)
$$;
create or replace function public.is_direction() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.current_app_role() in ('admin','direction'), false)
$$;
create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.current_app_role() in ('admin','direction','dept_head'), false)
$$;
create or replace function public.is_treasurer() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select role = 'admin' or is_treasurer from profiles
                   where id = auth.uid() and status = 'active'), false)
$$;
create or replace function public.is_active_member() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and status = 'active')
$$;
create or replace function public.my_department() returns uuid
language sql stable security definer set search_path = public as $$
  select department_id from profiles where id = auth.uid()
$$;

-- ---------- Création automatique du profil : TOUJOURS choriste ----------
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email, first_name, last_name)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'first_name',''),
          coalesce(new.raw_user_meta_data->>'last_name',''));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Anti-escalade de privilèges ----------
create or replace function public.guard_profile_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  if auth.uid() is null then return new; end if;
  if not public.is_admin() then
    if new.role is distinct from old.role or new.is_treasurer is distinct from old.is_treasurer then
      raise exception 'Modification du role ou du statut tresorier reservee a l''administrateur';
    end if;
  end if;
  if not public.is_direction() then
    if new.status is distinct from old.status or new.voice is distinct from old.voice
       or new.function_title is distinct from old.function_title
       or new.department_id is distinct from old.department_id
       or new.member_code is distinct from old.member_code
       or new.joined_at is distinct from old.joined_at then
      raise exception 'Champ reserve a la direction';
    end if;
  end if;
  return new;
end $$;
create trigger trg_guard_profile before update on profiles
  for each row execute function public.guard_profile_update();

-- ---------- Journal d'activité (non modifiable) ----------
create table audit_logs (
  id bigint generated always as identity primary key,
  table_name text not null,
  record_id text,
  action text not null,
  old_data jsonb,
  new_data jsonb,
  actor uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create or replace function public.log_changes() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into audit_logs(table_name, record_id, action, old_data, new_data)
  values (tg_table_name,
          coalesce((case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end)->>'id',''),
          tg_op,
          case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) end,
          case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) end);
  return coalesce(new, old);
end $$;
create or replace function public.block_mutation() returns trigger
language plpgsql as $$
begin raise exception 'Table % : modification/suppression interdite (historique non modifiable)', tg_table_name; end $$;
create trigger audit_no_change before update or delete on audit_logs
  for each row execute function public.block_mutation();

-- ---------- Discipline ----------
create table discipline_rules (
  id uuid primary key default gen_random_uuid(),
  label text not null,
  applies_to attendance_status not null check (applies_to in ('late','absent')),
  event_kind event_type,
  amount numeric(14,2) not null default 0 check (amount >= 0),
  currency_code text not null default 'BIF',
  is_active boolean not null default true,
  updated_by uuid default auth.uid(),
  updated_at timestamptz not null default now()
);

-- ---------- Événements & présences ----------
create table events (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  kind event_type not null,
  starts_at timestamptz not null,
  location text,
  responsible_id uuid references profiles(id) on delete set null,
  department_id uuid references departments(id) on delete set null,
  status event_status not null default 'planned',
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create table attendances (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references events(id) on delete cascade,
  member_id uuid not null references profiles(id) on delete cascade,
  status attendance_status not null,
  note text,
  recorded_by uuid default auth.uid(),
  recorded_at timestamptz not null default now(),
  unique (event_id, member_id)
);

-- ---------- Finances (registre à écriture seule) ----------
create table currencies (
  code text primary key, name text not null, symbol text not null, is_default boolean not null default false
);
insert into currencies values ('BIF','Franc burundais','FBU',true),('USD','Dollar US','$',false);

create table dues (
  id uuid primary key default gen_random_uuid(),
  member_id uuid not null references profiles(id) on delete restrict,
  label text not null,
  category tx_category not null,
  amount_due numeric(14,2) not null check (amount_due > 0),
  currency_code text not null references currencies(code) default 'BIF',
  due_date date,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);

create table transactions (
  id uuid primary key default gen_random_uuid(),
  receipt_no bigint generated always as identity unique,
  direction tx_direction not null,
  category tx_category not null,
  member_id uuid references profiles(id) on delete restrict,
  event_id uuid references events(id) on delete set null,
  due_id uuid references dues(id),
  amount numeric(14,2) not null check (amount > 0),
  currency_code text not null references currencies(code) default 'BIF',
  description text,
  reversal_of uuid references transactions(id),
  reason text,
  created_by uuid not null default auth.uid(),
  created_at timestamptz not null default now(),
  check (reversal_of is null or (reason is not null and length(trim(reason)) > 3))
);
create unique index one_reversal_per_tx on transactions(reversal_of) where reversal_of is not null;
create trigger tx_immutable before update or delete on transactions
  for each row execute function public.block_mutation();

-- ---------- Bibliothèque musicale ----------
create table songs (
  id uuid primary key default gen_random_uuid(),
  title text not null, composer text, category text, lyrics text,
  voice voice_part,
  audio_path text, score_path text, is_training_material boolean not null default false,
  created_by uuid default auth.uid(), created_at timestamptz not null default now()
);

-- ---------- Communication ----------
create table announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null, body text not null, is_urgent boolean not null default false,
  target_department uuid references departments(id), target_voice voice_part,
  allow_comments boolean not null default false,
  author_id uuid default auth.uid(), created_at timestamptz not null default now()
);
create table announcement_comments (
  id uuid primary key default gen_random_uuid(),
  announcement_id uuid not null references announcements(id) on delete cascade,
  author_id uuid not null default auth.uid() references profiles(id),
  body text not null, created_at timestamptz not null default now()
);
create table notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  title text not null, body text, kind text, is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create table notification_prefs (
  user_id uuid primary key references profiles(id) on delete cascade,
  rehearsals boolean not null default true, concerts boolean not null default true,
  finance boolean not null default true, announcements boolean not null default true,
  songs boolean not null default true
);
create table device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references profiles(id) on delete cascade,
  token text not null unique, platform text, created_at timestamptz not null default now()
);

-- ---------- Archives, spirituel, paramètres ----------
create table media_items (
  id uuid primary key default gen_random_uuid(),
  kind media_kind not null, title text not null, category text, taken_on date,
  storage_path text not null, event_id uuid references events(id) on delete set null,
  requires_member_consent boolean not null default true,
  uploaded_by uuid default auth.uid(), created_at timestamptz not null default now()
);
create table spiritual_resources (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('verse','meditation','prayer_program','teaching','resource')),
  title text not null, body text, publish_on date, author_id uuid default auth.uid(),
  created_at timestamptz not null default now()
);
create table app_settings (key text primary key, value jsonb not null, updated_by uuid default auth.uid(), updated_at timestamptz not null default now());
insert into app_settings(key,value) values ('app_name','"TROMPETTE CÉLESTE APP"'), ('default_currency','"BIF"'), ('motto','"Une voix, une foi, une mission."');
insert into departments(name) values ('Département musical'),('Département spirituel'),('Département financier'),
 ('Département communication'),('Département discipline'),('Département événementiel'),('Département technique');

-- ---------- Audit sur tables sensibles ----------
do $$ declare t text; begin
  foreach t in array array['profiles','departments','discipline_rules','events','attendances','dues','songs','announcements','app_settings','transactions']
  loop execute format('create trigger audit_%1$s after insert or update or delete on %1$s for each row execute function public.log_changes()', t); end loop;
end $$;

-- =====================================================================
-- ROW LEVEL SECURITY
-- =====================================================================
do $$ declare t text; begin
  foreach t in array array['departments','profiles','audit_logs','discipline_rules','events','attendances','currencies','transactions','dues',
   'songs','announcements','announcement_comments','notifications','notification_prefs','device_tokens','media_items','spiritual_resources','app_settings']
  loop execute format('alter table %I enable row level security', t); end loop;
end $$;

create policy prof_select on profiles for select using (
  id = auth.uid() or public.is_direction()
  or (public.current_app_role()='dept_head' and department_id = public.my_department()));
create policy prof_update_self on profiles for update using (id = auth.uid()) with check (id = auth.uid());
create policy prof_update_dir on profiles for update using (public.is_direction()) with check (public.is_direction());

create policy dep_read on departments for select using (public.is_active_member());
create policy dep_write on departments for all using (public.is_admin()) with check (public.is_admin());
create policy cur_read on currencies for select using (public.is_active_member());
create policy cur_write on currencies for all using (public.is_admin()) with check (public.is_admin());
create policy set_read on app_settings for select using (public.is_active_member());
create policy set_write on app_settings for all using (public.is_admin()) with check (public.is_admin());

create policy audit_read on audit_logs for select using (public.is_admin());

create policy rule_read on discipline_rules for select using (public.is_active_member());
create policy rule_write on discipline_rules for all using (public.is_direction()) with check (public.is_direction());

create policy ev_read on events for select using (public.is_active_member());
create policy ev_write on events for all using (public.is_staff()) with check (public.is_staff());

create policy att_read on attendances for select using (member_id = auth.uid() or public.is_staff());
create policy att_write on attendances for all using (public.is_staff()) with check (public.is_staff());

create policy tx_read on transactions for select using (member_id = auth.uid() or public.is_treasurer());
create policy tx_insert on transactions for insert with check (public.is_treasurer() and created_by = auth.uid());
create policy due_read on dues for select using (member_id = auth.uid() or public.is_treasurer());
create policy due_write on dues for all using (public.is_treasurer()) with check (public.is_treasurer());

create policy song_read on songs for select using (public.is_active_member());
create policy song_write on songs for all using (public.is_staff()) with check (public.is_staff());

create policy ann_read on announcements for select using (public.is_active_member()
  and (target_department is null or target_department = public.my_department() or public.is_staff())
  and (target_voice is null or target_voice = (select voice from profiles where id = auth.uid()) or public.is_staff()));
create policy ann_write on announcements for all using (public.is_direction()) with check (public.is_direction());
create policy com_read on announcement_comments for select using (public.is_active_member());
create policy com_insert on announcement_comments for insert with check (author_id = auth.uid()
  and exists (select 1 from announcements a where a.id = announcement_id and a.allow_comments));
create policy com_delete on announcement_comments for delete using (author_id = auth.uid() or public.is_direction());

create policy notif_own on notifications for select using (user_id = auth.uid());
create policy notif_mark on notifications for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy pref_own on notification_prefs for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy tok_own on device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy media_read on media_items for select using (public.is_active_member());
create policy media_write on media_items for all using (public.is_staff()) with check (public.is_staff());
create policy spi_read on spiritual_resources for select using (public.is_active_member());
create policy spi_write on spiritual_resources for all using (public.is_staff()) with check (public.is_staff());

-- =====================================================================
-- STORAGE (buckets privés)
-- =====================================================================
insert into storage.buckets (id, name, public) values
 ('avatars','avatars',false),('songs','songs',false),('media','media',false)
on conflict do nothing;

create policy "avatar read"   on storage.objects for select using (bucket_id='avatars' and (public.is_direction() or (storage.foldername(name))[1] = auth.uid()::text));
create policy "avatar write"  on storage.objects for insert with check (bucket_id='avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatar update" on storage.objects for update using (bucket_id='avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "songs read"    on storage.objects for select using (bucket_id='songs' and public.is_active_member());
create policy "songs write"   on storage.objects for insert with check (bucket_id='songs' and public.is_staff());
create policy "media read"    on storage.objects for select using (bucket_id='media' and public.is_active_member());
create policy "media write"   on storage.objects for insert with check (bucket_id='media' and public.is_staff());
