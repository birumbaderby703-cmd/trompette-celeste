-- À exécuter APRÈS 004a.
-- 1) Tout nouveau compte est « en attente » : aucun accès tant que la direction n'a pas validé.
alter table profiles alter column status set default 'pending';

-- 2) Code d'inscription : sans le bon code, le compte ne peut même pas être créé.
--    CHANGEZ la valeur ci-dessous, puis donnez le code uniquement aux choristes.
insert into app_settings(key, value) values ('registration_code', '"CHANGEZ-MOI-2026"')
on conflict (key) do update set value = excluded.value;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare code text;
begin
  select value #>> '{}' into code from app_settings where key = 'registration_code';
  if code is not null and code <> '' and coalesce(new.raw_user_meta_data->>'invite_code','') <> code then
    raise exception 'Code d''inscription invalide';
  end if;
  insert into profiles (id, email, first_name, last_name, phone, consent_data, consent_at, status)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'first_name',''),
          coalesce(new.raw_user_meta_data->>'last_name',''),
          nullif(new.raw_user_meta_data->>'phone',''),
          coalesce((new.raw_user_meta_data->>'consent_data')::boolean,false),
          case when coalesce((new.raw_user_meta_data->>'consent_data')::boolean,false) then now() end,
          'pending');
  return new;
end $$;

-- Pour changer le code plus tard :
-- update app_settings set value = '"NOUVEAU-CODE"' where key = 'registration_code';
