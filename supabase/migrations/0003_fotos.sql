-- =====================================================================
-- Clínica de Estética — Fotos de evolução
-- Autorizações de imagem (armazenamento ≠ divulgação), fotos vinculadas
-- ao atendimento, bucket privado. Rodar DEPOIS de 0001 e 0002.
-- =====================================================================

-- ---------------------------------------------------------------------
-- AUTORIZAÇÕES DE IMAGEM (histórico: cada registro é uma nova linha)
-- ---------------------------------------------------------------------
create type public.photo_consent_kind as enum ('armazenamento', 'divulgacao');

create table public.photo_consents (
  id               uuid primary key default gen_random_uuid(),
  patient_id       uuid not null references public.patients(id) on delete restrict,
  kind             public.photo_consent_kind not null,
  granted          boolean not null,
  declared_by      text not null check (length(trim(declared_by)) >= 3), -- quem autorizou (paciente ou responsável)
  notes            text,
  recorded_at      timestamptz not null default now(),
  recorded_by      uuid default auth.uid(),
  recorded_by_name text default public.current_staff_name()
);
create index photo_consents_idx on public.photo_consents (patient_id, kind, recorded_at desc);

create trigger photo_consents_immutable
  before update or delete on public.photo_consents
  for each row execute function public.forbid_change();

create view public.current_photo_consents with (security_invoker = true) as
select distinct on (patient_id, kind) patient_id, kind, granted, declared_by, recorded_at, recorded_by_name, notes
from public.photo_consents
order by patient_id, kind, recorded_at desc;

create or replace function public.has_photo_consent(p_patient uuid, p_kind public.photo_consent_kind)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((
    select granted from public.photo_consents
    where patient_id = p_patient and kind = p_kind
    order by recorded_at desc limit 1
  ), false)
$$;

create or replace function public.photo_consents_events()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform public.add_patient_event(new.patient_id, 'foto',
    case when new.granted then 'Autorização concedida' else 'Autorização não concedida' end
      || ': ' || case new.kind when 'armazenamento' then 'registro e armazenamento de imagens'
                               else 'divulgação de imagens' end,
    'Declarado por ' || new.declared_by, new.id::text);
  return new;
end $$;

create trigger photo_consents_events after insert on public.photo_consents
  for each row execute function public.photo_consents_events();

-- ---------------------------------------------------------------------
-- FOTOS
-- ---------------------------------------------------------------------
create table public.patient_photos (
  id               uuid primary key default gen_random_uuid(),
  patient_id       uuid not null references public.patients(id) on delete restrict,
  session_id       uuid references public.sessions(id) on delete restrict,
  storage_path     text not null unique check (storage_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$'),
  taken_at         timestamptz not null default now(),
  procedure_name   text,
  session_label    text,              -- ex.: "Sessão 2", "Inicial"
  angle            text,              -- ex.: Frente, Perfil direito
  caption          text,
  notes            text,
  width            int,
  height           int,
  archived         boolean not null default false,
  archive_reason   text,
  created_by       uuid default auth.uid(),
  created_by_name  text default public.current_staff_name(),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (split_part(storage_path, '/', 1) = patient_id::text)
);
create index patient_photos_idx on public.patient_photos (patient_id, taken_at desc) where not archived;

create trigger patient_photos_touch before update on public.patient_photos
  for each row execute function public.touch_updated_at();
create trigger patient_photos_audit after update on public.patient_photos
  for each row execute function public.audit_row_update();

create or replace function public.patient_photos_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if not public.has_photo_consent(new.patient_id, 'armazenamento') then
      raise exception 'A paciente não autorizou o registro e armazenamento de imagens' using errcode = '42501';
    end if;
  else
    if new.patient_id <> old.patient_id or new.storage_path <> old.storage_path then
      raise exception 'Paciente e arquivo da foto não podem ser alterados' using errcode = '22023';
    end if;
    if old.archived and not new.archived then
      raise exception 'Foto arquivada não volta para a galeria' using errcode = '22023';
    end if;
    if new.archived and not old.archived and coalesce(trim(new.archive_reason), '') = '' then
      raise exception 'Informe o motivo para arquivar a foto' using errcode = '22023';
    end if;
  end if;
  if new.session_id is not null and not exists (
       select 1 from public.sessions s where s.id = new.session_id and s.patient_id = new.patient_id) then
    raise exception 'O atendimento não pertence a esta paciente' using errcode = '22023';
  end if;
  return new;
end $$;

create trigger patient_photos_guard before insert or update on public.patient_photos
  for each row execute function public.patient_photos_guard();

create or replace function public.patient_photos_events()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    perform public.add_patient_event(new.patient_id, 'foto', 'Foto de evolução adicionada',
      concat_ws(' · ', new.procedure_name, new.session_label, new.angle), new.id::text);
  elsif new.archived and not old.archived then
    perform public.add_patient_event(new.patient_id, 'foto', 'Foto arquivada', new.archive_reason, new.id::text);
  end if;
  return new;
end $$;

create trigger patient_photos_events after insert or update on public.patient_photos
  for each row execute function public.patient_photos_events();

-- ---------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------
alter table public.photo_consents enable row level security;
alter table public.patient_photos enable row level security;

create policy photo_consents_select on public.photo_consents for select to authenticated using (public.is_staff());
create policy photo_consents_insert on public.photo_consents for insert to authenticated with check (public.is_staff());

create policy patient_photos_select on public.patient_photos for select to authenticated using (public.is_staff());
create policy patient_photos_insert on public.patient_photos for insert to authenticated with check (public.is_staff());
create policy patient_photos_update on public.patient_photos for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

revoke all on public.photo_consents, public.patient_photos, public.current_photo_consents from anon;
revoke update, delete, truncate on public.photo_consents from authenticated;
revoke delete, truncate on public.patient_photos from authenticated;
grant select, insert on public.photo_consents to authenticated;
grant select, insert, update on public.patient_photos to authenticated;
grant select on public.current_photo_consents to authenticated;

-- ---------------------------------------------------------------------
-- STORAGE: bucket privado, só a equipe lê/envia; ninguém apaga pelo app
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('patient-photos', 'patient-photos', false, 15728640, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false;

create policy patient_photos_storage_select on storage.objects for select to authenticated
  using (bucket_id = 'patient-photos' and public.is_staff());

create policy patient_photos_storage_insert on storage.objects for insert to authenticated
  with check (
    bucket_id = 'patient-photos'
    and public.is_staff()
    and public.has_photo_consent((storage.foldername(name))[1]::uuid, 'armazenamento')
  );
