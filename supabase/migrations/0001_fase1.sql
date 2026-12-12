-- =====================================================================
-- Clínica de Estética — Fase 1
-- Equipe (login), pacientes, anamnese fixa com histórico de versões,
-- observações, linha do tempo e auditoria.
--
-- Rodar no Supabase: SQL Editor > colar tudo > Run.
-- Regras gerais:
--   * Só usuários da equipe (tabela profiles, active = true) acessam dados.
--   * Nada de dados clínicos é apagado pelo app (sem políticas de DELETE).
--   * Versões da anamnese e auditoria são imutáveis (triggers bloqueiam
--     UPDATE/DELETE, inclusive para quem tem acesso direto ao banco via API).
-- =====================================================================

create extension if not exists unaccent with schema extensions;
create extension if not exists pg_trgm  with schema extensions;

-- Unaccent imutável (necessário para coluna gerada / índice)
create or replace function public.f_unaccent(text)
returns text
language sql immutable parallel safe strict
set search_path = ''
as $$ select extensions.unaccent('extensions.unaccent'::regdictionary, $1) $$;

-- ---------------------------------------------------------------------
-- EQUIPE
-- ---------------------------------------------------------------------
create table public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (length(trim(display_name)) > 0),
  active       boolean not null default true,
  created_at   timestamptz not null default now()
);

-- Cria o perfil automaticamente quando um usuário é criado no painel
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data->>'display_name'), ''),
             split_part(new.email, '@', 1))
  )
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_staff()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = auth.uid() and active
  )
$$;

create or replace function public.current_staff_name()
returns text
language sql stable security definer
set search_path = ''
as $$
  select display_name from public.profiles where id = auth.uid()
$$;

-- ---------------------------------------------------------------------
-- PACIENTES
-- ---------------------------------------------------------------------
create table public.patients (
  id          uuid primary key default gen_random_uuid(),
  full_name   text not null check (length(trim(full_name)) >= 3),
  birth_date  date check (birth_date is null or birth_date between '1900-01-01' and current_date),
  cpf         text unique check (cpf is null or cpf ~ '^\d{11}$'),
  phone       text check (phone is null or phone ~ '^\d{10,11}$'),
  whatsapp    text check (whatsapp is null or whatsapp ~ '^\d{10,11}$'),
  email       text check (email is null or email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  address     text,
  created_at  timestamptz not null default now(),
  created_by  uuid references public.profiles(id) default auth.uid(),
  updated_at  timestamptz not null default now(),
  search_name text generated always as (lower(public.f_unaccent(full_name))) stored
);

create index patients_search_name_trgm on public.patients
  using gin (search_name extensions.gin_trgm_ops);
create index patients_created_at_idx on public.patients (created_at desc);
create index patients_phone_idx on public.patients (phone);
create index patients_whatsapp_idx on public.patients (whatsapp);

-- ---------------------------------------------------------------------
-- LINHA DO TEMPO (alimentada só por triggers)
-- ---------------------------------------------------------------------
create table public.patient_events (
  id          bigint generated always as identity primary key,
  patient_id  uuid not null references public.patients(id) on delete restrict,
  occurred_at timestamptz not null default now(),
  kind        text not null,      -- cadastro | anamnese | observacao | ...
  title       text not null,
  description text,
  ref_id      text,
  actor_id    uuid,
  actor_name  text
);
create index patient_events_patient_idx on public.patient_events (patient_id, occurred_at desc);

create or replace function public.add_patient_event(
  p_patient uuid, p_kind text, p_title text, p_description text, p_ref text)
returns void
language sql security definer
set search_path = ''
as $$
  insert into public.patient_events (patient_id, kind, title, description, ref_id, actor_id, actor_name)
  values (p_patient, p_kind, p_title, p_description, p_ref, auth.uid(), public.current_staff_name());
$$;
revoke execute on function public.add_patient_event(uuid, text, text, text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- AUDITORIA GENÉRICA (cadastro e observações)
-- ---------------------------------------------------------------------
create table public.audit_log (
  id          bigint generated always as identity primary key,
  table_name  text not null,
  row_id      text not null,
  action      text not null,
  changed_at  timestamptz not null default now(),
  changed_by  uuid,
  changed_by_name text,
  old_data    jsonb,
  new_data    jsonb
);
create index audit_log_row_idx on public.audit_log (table_name, row_id, changed_at desc);

create or replace function public.audit_row_update()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if to_jsonb(old) is distinct from to_jsonb(new) then
    insert into public.audit_log (table_name, row_id, action, changed_by, changed_by_name, old_data, new_data)
    values (tg_table_name, old.id::text, tg_op, auth.uid(), public.current_staff_name(),
            to_jsonb(old), to_jsonb(new));
  end if;
  return new;
end $$;

create or replace function public.forbid_change()
returns trigger
language plpgsql
as $$
begin
  raise exception 'Registro de histórico não pode ser alterado nem apagado (%).', tg_table_name
    using errcode = 'P0001';
end $$;

create trigger audit_log_immutable
  before update or delete on public.audit_log
  for each row execute function public.forbid_change();

create trigger patient_events_immutable
  before update or delete on public.patient_events
  for each row execute function public.forbid_change();

-- Paciente: updated_at + auditoria + evento de cadastro
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger patients_touch
  before update on public.patients
  for each row execute function public.touch_updated_at();

create trigger patients_audit
  after update on public.patients
  for each row execute function public.audit_row_update();

-- ---------------------------------------------------------------------
-- ANAMNESE
-- answers = { "1": {"resposta": "sim"|"nao"|"nao_sabe"|null, "detalhe": "..."}, ... }
-- As perguntas ficam fixas no app (template_version = 1); o banco só
-- aceita as chaves 1..31 e as opções válidas de cada pergunta.
-- ---------------------------------------------------------------------
create type public.anamnesis_status as enum ('rascunho', 'finalizada', 'atualizada');

create table public.anamneses (
  id               uuid primary key default gen_random_uuid(),
  patient_id       uuid not null unique references public.patients(id) on delete restrict,
  template_version int  not null default 1,
  status           public.anamnesis_status not null default 'rascunho',
  answers          jsonb not null default '{}'::jsonb check (jsonb_typeof(answers) = 'object'),
  notes            text,
  finalized_at     timestamptz,
  finalized_by     uuid,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  updated_by       uuid
);

create table public.anamnesis_versions (
  id               bigint generated always as identity primary key,
  anamnesis_id     uuid not null references public.anamneses(id) on delete restrict,
  patient_id       uuid not null references public.patients(id) on delete restrict,
  version_number   int  not null,
  changed_at       timestamptz not null default now(),
  changed_by       uuid,
  changed_by_name  text,
  previous_status  public.anamnesis_status,
  new_status       public.anamnesis_status not null,
  previous_answers jsonb not null,
  new_answers      jsonb not null,
  previous_notes   text,
  new_notes        text,
  unique (anamnesis_id, version_number)
);
create index anamnesis_versions_idx on public.anamnesis_versions (anamnesis_id, version_number desc);

create trigger anamnesis_versions_immutable
  before update or delete on public.anamnesis_versions
  for each row execute function public.forbid_change();

create or replace function public.validate_anamnesis_answers(a jsonb)
returns void
language plpgsql immutable
as $$
declare
  k text;
  v jsonb;
  r text;
begin
  for k, v in select * from jsonb_each(a) loop
    if k !~ '^\d+$' or k::int not between 1 and 31 then
      raise exception 'Pergunta inexistente na ficha: %', k using errcode = '22023';
    end if;
    if jsonb_typeof(v) <> 'object' then
      raise exception 'Resposta inválida na pergunta %', k using errcode = '22023';
    end if;
    r := v->>'resposta';
    if r is not null and r not in ('sim', 'nao', 'nao_sabe') then
      raise exception 'Opção inválida na pergunta %: %', k, r using errcode = '22023';
    end if;
    if r = 'nao_sabe' and k <> '18' then
      raise exception 'A opção "Não sabe" só existe na pergunta 18' using errcode = '22023';
    end if;
  end loop;
end $$;

create or replace function public.anamneses_before_update()
returns trigger
language plpgsql
as $$
begin
  if new.patient_id <> old.patient_id or new.template_version <> old.template_version
     or new.id <> old.id or new.created_at <> old.created_at then
    raise exception 'Campos estruturais da ficha não podem ser alterados' using errcode = '42501';
  end if;

  perform public.validate_anamnesis_answers(new.answers);

  -- Ficha finalizada nunca volta a rascunho
  if old.status <> 'rascunho' and new.status = 'rascunho' then
    raise exception 'Ficha finalizada não pode voltar a rascunho' using errcode = '22023';
  end if;

  -- Primeira finalização
  if old.status = 'rascunho' and new.status in ('finalizada', 'atualizada') then
    new.status := 'finalizada';
    new.finalized_at := now();
    new.finalized_by := auth.uid();
  else
    new.finalized_at := old.finalized_at;
    new.finalized_by := old.finalized_by;
  end if;

  -- Edição após finalizada => "atualizada"
  if old.status in ('finalizada', 'atualizada')
     and (new.answers is distinct from old.answers or new.notes is distinct from old.notes) then
    new.status := 'atualizada';
  elsif old.status in ('finalizada', 'atualizada') then
    new.status := old.status;
  end if;

  if new.answers is not distinct from old.answers
     and new.notes is not distinct from old.notes
     and new.status = old.status then
    new.updated_at := old.updated_at;
    new.updated_by := old.updated_by;
  else
    new.updated_at := now();
    new.updated_by := auth.uid();
  end if;
  return new;
end $$;

create trigger anamneses_before_update
  before update on public.anamneses
  for each row execute function public.anamneses_before_update();

create or replace function public.anamneses_after_update()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
declare
  next_version int;
  label text;
begin
  if new.answers is not distinct from old.answers
     and new.notes is not distinct from old.notes
     and new.status = old.status then
    return new;
  end if;

  select coalesce(max(version_number), 0) + 1 into next_version
  from public.anamnesis_versions where anamnesis_id = new.id;

  insert into public.anamnesis_versions (
    anamnesis_id, patient_id, version_number, changed_by, changed_by_name,
    previous_status, new_status, previous_answers, new_answers, previous_notes, new_notes)
  values (
    new.id, new.patient_id, next_version, auth.uid(), public.current_staff_name(),
    old.status, new.status, old.answers, new.answers, old.notes, new.notes);

  label := case
    when old.status = 'rascunho' and new.status = 'finalizada' then 'Anamnese finalizada'
    when new.status = 'atualizada' then 'Anamnese atualizada'
    else 'Rascunho da anamnese salvo'
  end;
  perform public.add_patient_event(new.patient_id, 'anamnese', label,
                                   'Versão ' || next_version, new.id::text);
  return new;
end $$;

create trigger anamneses_after_update
  after update on public.anamneses
  for each row execute function public.anamneses_after_update();

create or replace function public.anamneses_before_insert()
returns trigger
language plpgsql
as $$
begin
  perform public.validate_anamnesis_answers(new.answers);
  new.status := 'rascunho';
  new.finalized_at := null;
  new.finalized_by := null;
  return new;
end $$;

create trigger anamneses_before_insert
  before insert on public.anamneses
  for each row execute function public.anamneses_before_insert();

-- Nova paciente => ficha padrão criada automaticamente + evento
create or replace function public.patients_after_insert()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.anamneses (patient_id) values (new.id);
  perform public.add_patient_event(new.id, 'cadastro', 'Paciente cadastrada', null, new.id::text);
  return new;
end $$;

create trigger patients_after_insert
  after insert on public.patients
  for each row execute function public.patients_after_insert();

-- ---------------------------------------------------------------------
-- OBSERVAÇÕES
-- ---------------------------------------------------------------------
create table public.patient_notes (
  id              uuid primary key default gen_random_uuid(),
  patient_id      uuid not null references public.patients(id) on delete restrict,
  content         text not null check (length(trim(content)) > 0),
  created_at      timestamptz not null default now(),
  created_by      uuid default auth.uid(),
  created_by_name text default public.current_staff_name(),
  updated_at      timestamptz not null default now()
);
create index patient_notes_patient_idx on public.patient_notes (patient_id, created_at desc);

create trigger patient_notes_touch
  before update on public.patient_notes
  for each row execute function public.touch_updated_at();

create trigger patient_notes_audit
  after update on public.patient_notes
  for each row execute function public.audit_row_update();

create or replace function public.patient_notes_after_insert()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  perform public.add_patient_event(new.patient_id, 'observacao', 'Observação adicionada',
                                   left(new.content, 140), new.id::text);
  return new;
end $$;

create trigger patient_notes_after_insert
  after insert on public.patient_notes
  for each row execute function public.patient_notes_after_insert();

-- ---------------------------------------------------------------------
-- BUSCA E DASHBOARD
-- ---------------------------------------------------------------------
create or replace function public.search_patients(q text, lim int default 30)
returns setof public.patients
language sql stable
set search_path = ''
as $$
  select p.* from public.patients p
  where public.is_staff()
    and p.search_name like '%' ||
        replace(replace(replace(lower(public.f_unaccent(trim(coalesce(q, '')))),
          '\', '\\'), '%', '\%'), '_', '\_') || '%'
  order by p.full_name
  limit greatest(1, least(lim, 100))
$$;

-- Busca restrita por CPF ou telefone (só dígitos; mínimo 4)
create or replace function public.search_patients_by_document(q text, lim int default 30)
returns setof public.patients
language sql stable
set search_path = ''
as $$
  with d as (select regexp_replace(coalesce(q, ''), '\D', '', 'g') as digits)
  select p.* from public.patients p, d
  where public.is_staff()
    and length(d.digits) >= 4
    and (p.cpf like '%' || d.digits || '%'
         or p.phone like '%' || d.digits || '%'
         or p.whatsapp like '%' || d.digits || '%')
  order by p.full_name
  limit greatest(1, least(lim, 100))
$$;

create or replace function public.dashboard_stats()
returns jsonb
language sql stable
set search_path = ''
as $$
  select case when not public.is_staff() then null else jsonb_build_object(
    'total_patients', (select count(*) from public.patients),
    'patients_this_month', (select count(*) from public.patients
        where created_at >= date_trunc('month', now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo'),
    'anamneses_draft', (select count(*) from public.anamneses where status = 'rascunho'),
    'anamneses_done', (select count(*) from public.anamneses where status <> 'rascunho')
  ) end
$$;

-- ---------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------
alter table public.profiles           enable row level security;
alter table public.patients           enable row level security;
alter table public.anamneses          enable row level security;
alter table public.anamnesis_versions enable row level security;
alter table public.patient_notes      enable row level security;
alter table public.patient_events     enable row level security;
alter table public.audit_log          enable row level security;

create policy profiles_select on public.profiles for select to authenticated using (public.is_staff());
create policy profiles_update_self on public.profiles for update to authenticated
  using (id = auth.uid() and public.is_staff()) with check (id = auth.uid());

create policy patients_select on public.patients for select to authenticated using (public.is_staff());
create policy patients_insert on public.patients for insert to authenticated with check (public.is_staff());
create policy patients_update on public.patients for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

create policy anamneses_select on public.anamneses for select to authenticated using (public.is_staff());
create policy anamneses_update on public.anamneses for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

create policy anamnesis_versions_select on public.anamnesis_versions for select to authenticated using (public.is_staff());

create policy patient_notes_select on public.patient_notes for select to authenticated using (public.is_staff());
create policy patient_notes_insert on public.patient_notes for insert to authenticated with check (public.is_staff());
create policy patient_notes_update on public.patient_notes for update to authenticated
  using (public.is_staff()) with check (public.is_staff());

create policy patient_events_select on public.patient_events for select to authenticated using (public.is_staff());
create policy audit_log_select on public.audit_log for select to authenticated using (public.is_staff());

-- Privilégios: nada para anon; equipe sem DELETE
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
revoke delete, truncate on all tables in schema public from authenticated;
grant select on all tables in schema public to authenticated;
grant insert, update on public.patients, public.patient_notes to authenticated;
grant update on public.anamneses, public.profiles to authenticated;
revoke insert, update on public.anamnesis_versions, public.patient_events, public.audit_log from authenticated;

revoke execute on function public.search_patients(text, int) from public, anon;
revoke execute on function public.search_patients_by_document(text, int) from public, anon;
revoke execute on function public.dashboard_stats() from public, anon;
grant execute on function public.search_patients(text, int) to authenticated;
grant execute on function public.search_patients_by_document(text, int) to authenticated;
grant execute on function public.dashboard_stats() to authenticated;
