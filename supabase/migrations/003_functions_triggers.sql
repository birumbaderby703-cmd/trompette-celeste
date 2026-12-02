-- =====================================================================
-- Phases 2-7 : fonctions métier, notifications, rappels, validation fichiers
-- À exécuter APRÈS 001_schema.sql
-- =====================================================================

-- Annuaire minimal (nom + pupitre) visible par les membres actifs
create or replace view public.public_directory as
  select id, first_name, last_name, voice from profiles where public.is_active_member();
grant select on public.public_directory to authenticated;

-- Le trésorier doit pouvoir lister les membres
drop policy if exists prof_select on profiles;
create policy prof_select on profiles for select using (
  id = auth.uid() or public.is_direction() or public.is_treasurer()
  or (public.current_app_role()='dept_head' and department_id = public.my_department()));

-- Inscription : récupère téléphone et consentement
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, email, first_name, last_name, phone, consent_data, consent_at)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'first_name',''),
          coalesce(new.raw_user_meta_data->>'last_name',''),
          nullif(new.raw_user_meta_data->>'phone',''),
          coalesce((new.raw_user_meta_data->>'consent_data')::boolean,false),
          case when coalesce((new.raw_user_meta_data->>'consent_data')::boolean,false) then now() end);
  return new;
end $$;

-- Garde des profils avec contournement interne contrôlé (anonymisation)
create or replace function public.guard_profile_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  if auth.uid() is null or coalesce(current_setting('app.bypass_guard', true),'') = '1' then return new; end if;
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

-- Pénalités automatiques liées aux absences/retards
alter table dues add column if not exists event_id uuid references events(id) on delete set null;
create unique index if not exists one_penalty_per_event on dues(member_id, event_id, category) where event_id is not null;

create or replace function public.apply_discipline(p_event uuid) returns int
language plpgsql security definer set search_path = public as $$
declare n int := 0; r record; v_kind event_type; rule record;
begin
  if not public.is_staff() then raise exception 'Acces refuse'; end if;
  select kind into v_kind from events where id = p_event;
  for r in select member_id, status from attendances where event_id = p_event and status in ('late','absent') loop
    select * into rule from discipline_rules
      where is_active and applies_to = r.status and amount > 0 and (event_kind is null or event_kind = v_kind)
      order by (event_kind is null) limit 1;
    if found then
      insert into dues(member_id,label,category,amount_due,currency_code,event_id)
      values (r.member_id, rule.label, 'penalty', rule.amount, rule.currency_code, p_event)
      on conflict do nothing;
      if found then n := n + 1; end if;
    end if;
  end loop;
  return n;
end $$;

-- Statistiques du tableau de bord (direction)
create or replace function public.dashboard_stats() returns jsonb
language plpgsql security definer set search_path = public as $$
declare res jsonb;
begin
  if not public.is_direction() then return null; end if;
  res := jsonb_build_object(
    'members_total',(select count(*) from profiles),
    'members_active',(select count(*) from profiles where status='active'),
    'voices',(select coalesce(jsonb_object_agg(voice::text,c),'{}'::jsonb) from (select voice,count(*) c from profiles where voice is not null and status='active' group by voice) v),
    'attendance',(select coalesce(jsonb_object_agg(status::text,c),'{}'::jsonb) from (select status,count(*) c from attendances group by status) a),
    'events_count',(select count(*) from events));
  if public.is_treasurer() then
    res := res || jsonb_build_object('finance',(select coalesce(jsonb_object_agg(currency_code,j),'{}'::jsonb) from (
      select currency_code, jsonb_build_object(
        'income', sum(case when direction='income' then (case when reversal_of is null then amount else -amount end) else 0 end),
        'expense',sum(case when direction='expense' then (case when reversal_of is null then amount else -amount end) else 0 end)) j
      from transactions group by currency_code) f));
  end if;
  return res;
end $$;

-- Notifications (internes) respectant les préférences
create or replace function public.notify_members(p_title text, p_body text, p_kind text, p_voice voice_part default null, p_dept uuid default null)
returns void language sql security definer set search_path = public as $$
  insert into notifications(user_id,title,body,kind)
  select p.id, p_title, p_body, p_kind from profiles p
  where p.status='active' and (p_voice is null or p.voice=p_voice) and (p_dept is null or p.department_id=p_dept)
    and coalesce((select case p_kind when 'rehearsal' then np.rehearsals when 'concert' then np.concerts
                   when 'finance' then np.finance when 'announcement' then np.announcements when 'song' then np.songs else true end
                  from notification_prefs np where np.user_id=p.id), true);
$$;
revoke execute on function public.notify_members(text,text,text,voice_part,uuid) from public, anon, authenticated;

create or replace function public.trg_event_notify() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text := case new.kind when 'repetition' then 'rehearsal' when 'concert' then 'concert' else 'event' end;
begin
  if tg_op = 'INSERT' then
    perform public.notify_members('Nouvel evenement : '||new.title,
      to_char(new.starts_at at time zone 'Africa/Bujumbura','DD/MM/YYYY HH24:MI')||coalesce(' - '||new.location,''), k);
  elsif new.starts_at is distinct from old.starts_at then
    perform public.notify_members('Changement d''horaire : '||new.title,
      'Nouvelle date : '||to_char(new.starts_at at time zone 'Africa/Bujumbura','DD/MM/YYYY HH24:MI'), k);
  end if;
  return new;
end $$;
create trigger notify_events after insert or update on events for each row execute function public.trg_event_notify();

create or replace function public.trg_announcement_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.notify_members(case when new.is_urgent then 'URGENT : ' else 'Annonce : ' end || new.title,
    left(new.body,140), case when new.is_urgent then 'urgent' else 'announcement' end, new.target_voice, new.target_department);
  return new;
end $$;
create trigger notify_announcements after insert on announcements for each row execute function public.trg_announcement_notify();

create or replace function public.trg_song_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin perform public.notify_members('Nouveau chant : '||new.title, coalesce(new.composer,''), 'song', new.voice); return new; end $$;
create trigger notify_songs after insert on songs for each row execute function public.trg_song_notify();

create or replace function public.trg_due_notify() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into notifications(user_id,title,body,kind)
  select new.member_id, 'Nouvelle contribution : '||new.label, new.amount_due||' '||new.currency_code, 'finance'
  where coalesce((select finance from notification_prefs where user_id=new.member_id), true);
  return new;
end $$;
create trigger notify_dues after insert on dues for each row execute function public.trg_due_notify();

-- Rappels 24h avant (à planifier avec pg_cron, voir README)
create table if not exists event_reminders(event_id uuid primary key references events(id) on delete cascade, sent_at timestamptz not null default now());
alter table event_reminders enable row level security;
create or replace function public.send_event_reminders() returns void
language plpgsql security definer set search_path = public as $$
declare e record;
begin
  for e in select * from events where status in ('planned','confirmed')
      and starts_at between now() and now() + interval '24 hours'
      and not exists (select 1 from event_reminders r where r.event_id = events.id) loop
    perform public.notify_members('Rappel : '||e.title,
      to_char(e.starts_at at time zone 'Africa/Bujumbura','DD/MM/YYYY HH24:MI')||coalesce(' - '||e.location,''),
      case e.kind when 'repetition' then 'rehearsal' when 'concert' then 'concert' else 'event' end);
    insert into event_reminders(event_id) values (e.id);
  end loop;
end $$;
revoke execute on function public.send_event_reminders() from public, anon, authenticated;

-- Droit à l'effacement : anonymisation (les écritures financières sont conservées)
create or replace function public.anonymize_me() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Non connecte'; end if;
  perform set_config('app.bypass_guard','1',true);
  update profiles set first_name='Compte', last_name='supprime', phone=null, email=null, photo_path=null,
    status='inactive', consent_data=false, consent_media=false where id = auth.uid();
  delete from device_tokens where user_id = auth.uid();
  delete from notifications where user_id = auth.uid();
end $$;

-- Validation des fichiers côté serveur (taille + types MIME)
update storage.buckets set file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'] where id = 'avatars';
update storage.buckets set file_size_limit = 52428800,
  allowed_mime_types = array['audio/mpeg','audio/mp4','audio/wav','audio/x-wav','audio/aac','audio/ogg','application/pdf','image/jpeg','image/png','image/webp'] where id = 'songs';
update storage.buckets set file_size_limit = 52428800,
  allowed_mime_types = array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime','audio/mpeg','audio/mp4','audio/wav','audio/x-wav','application/pdf'] where id = 'media';

create policy "songs delete" on storage.objects for delete using (bucket_id='songs' and public.is_staff());
create policy "media delete" on storage.objects for delete using (bucket_id='media' and public.is_staff());

-- Planification des rappels (activer d'abord l'extension pg_cron : Database > Extensions)
-- select cron.schedule('event-reminders','*/30 * * * *','select public.send_event_reminders()');
