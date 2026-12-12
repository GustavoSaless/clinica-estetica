-- =====================================================================
-- Clínica de Estética — BANCO COMPLETO
-- Cole tudo no Supabase > SQL Editor > Run, num projeto NOVO.
-- Equivale a rodar as migrations 0001 a 0004 nesta ordem.
-- =====================================================================


-- >>>>>>>>>>>>>>>>>>>> 0001_fase1.sql <<<<<<<<<<<<<<<<<<<<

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


-- >>>>>>>>>>>>>>>>>>>> 0002_fase2.sql <<<<<<<<<<<<<<<<<<<<

-- =====================================================================
-- Clínica de Estética — Fase 2
-- Procedimentos (catálogo), agenda sem conflito de horário, atendimentos
-- com histórico, pagamentos parciais, despesas, resumo financeiro.
-- Rodar DEPOIS de 0001_fase1.sql.
--
-- Valores em numeric(10,2). "Recebido" = soma dos pagamentos não
-- estornados. Pendente = cobrado − recebido. Pendente nunca entra como
-- recebido. Dias contados no fuso America/Sao_Paulo.
-- =====================================================================

-- Formata moeda no padrão brasileiro: R$ 1.234,56
create or replace function public.fmt_brl(v numeric)
returns text language sql immutable as $$
  select 'R$ ' || translate(to_char(coalesce(v, 0), 'FM999,999,990.00'), ',.', '.,')
$$;

-- ---------------------------------------------------------------------
-- CATÁLOGO DE PROCEDIMENTOS
-- ---------------------------------------------------------------------
create table public.procedures (
  id                   uuid primary key default gen_random_uuid(),
  name                 text not null check (length(trim(name)) >= 2),
  default_price        numeric(10,2) not null default 0 check (default_price >= 0),
  default_duration_min int not null default 60 check (default_duration_min between 5 and 720),
  active               boolean not null default true,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);
create unique index procedures_name_uniq on public.procedures (lower(public.f_unaccent(name)));

create trigger procedures_touch before update on public.procedures
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- AGENDA
-- ---------------------------------------------------------------------
create type public.appointment_status as enum
  ('agendado', 'confirmado', 'em_atendimento', 'concluido', 'cancelado', 'nao_compareceu');

create table public.appointments (
  id             uuid primary key default gen_random_uuid(),
  patient_id     uuid not null references public.patients(id) on delete restrict,
  procedure_id   uuid references public.procedures(id) on delete restrict,
  procedure_name text not null check (length(trim(procedure_name)) >= 2),
  starts_at      timestamptz not null,
  ends_at        timestamptz not null,
  status         public.appointment_status not null default 'agendado',
  notes          text,
  created_by     uuid default auth.uid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  check (ends_at > starts_at),
  check (ends_at - starts_at <= interval '12 hours'),
  -- Impede conflito de horário entre agendamentos ativos
  constraint appointments_no_overlap exclude using gist (
    tstzrange(starts_at, ends_at, '[)') with &&
  ) where (status in ('agendado', 'confirmado', 'em_atendimento', 'concluido'))
);
create index appointments_starts_idx on public.appointments (starts_at);
create index appointments_patient_idx on public.appointments (patient_id, starts_at desc);

create trigger appointments_touch before update on public.appointments
  for each row execute function public.touch_updated_at();
create trigger appointments_audit after update on public.appointments
  for each row execute function public.audit_row_update();

create or replace function public.appointment_status_label(s public.appointment_status)
returns text language sql immutable as $$
  select case s
    when 'agendado' then 'Agendado' when 'confirmado' then 'Confirmado'
    when 'em_atendimento' then 'Em atendimento' when 'concluido' then 'Concluído'
    when 'cancelado' then 'Cancelado' else 'Não compareceu' end
$$;

create or replace function public.appointments_guard()
returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and new.patient_id <> old.patient_id then
    raise exception 'Não é possível trocar a paciente de um agendamento' using errcode = '22023';
  end if;
  return new;
end $$;

create trigger appointments_guard before update on public.appointments
  for each row execute function public.appointments_guard();

create or replace function public.appointments_events()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  when_txt text := to_char(new.starts_at at time zone 'America/Sao_Paulo', 'DD/MM/YYYY "às" HH24:MI');
begin
  if tg_op = 'INSERT' then
    perform public.add_patient_event(new.patient_id, 'agenda', 'Agendamento criado',
      new.procedure_name || ' — ' || when_txt, new.id::text);
  else
    if new.starts_at <> old.starts_at or new.ends_at <> old.ends_at then
      perform public.add_patient_event(new.patient_id, 'agenda', 'Agendamento remarcado',
        new.procedure_name || ' — de ' ||
        to_char(old.starts_at at time zone 'America/Sao_Paulo', 'DD/MM/YYYY HH24:MI') ||
        ' para ' || when_txt, new.id::text);
    end if;
    if new.status <> old.status then
      perform public.add_patient_event(new.patient_id, 'agenda',
        'Agendamento: ' || public.appointment_status_label(new.status),
        new.procedure_name || ' — ' || when_txt, new.id::text);
    end if;
  end if;
  return new;
end $$;

create trigger appointments_events after insert or update on public.appointments
  for each row execute function public.appointments_events();

-- ---------------------------------------------------------------------
-- ATENDIMENTOS (sessões)
-- ---------------------------------------------------------------------
create table public.sessions (
  id                 uuid primary key default gen_random_uuid(),
  patient_id         uuid not null references public.patients(id) on delete restrict,
  appointment_id     uuid unique references public.appointments(id) on delete restrict,
  procedure_id       uuid references public.procedures(id) on delete restrict,
  procedure_name     text not null check (length(trim(procedure_name)) >= 2),
  performed_at       timestamptz not null default now(),
  region             text,
  products           text,
  professional_notes text,
  evolution          text,
  aftercare          text,
  amount_charged     numeric(10,2) not null default 0 check (amount_charged >= 0),
  calc_items         jsonb check (calc_items is null or jsonb_typeof(calc_items) = 'array'),
  created_by         uuid default auth.uid(),
  created_by_name    text default public.current_staff_name(),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index sessions_patient_idx on public.sessions (patient_id, performed_at desc);
create index sessions_performed_idx on public.sessions (performed_at desc);

create trigger sessions_touch before update on public.sessions
  for each row execute function public.touch_updated_at();
create trigger sessions_audit after update on public.sessions
  for each row execute function public.audit_row_update();

-- ---------------------------------------------------------------------
-- PAGAMENTOS (parciais; nunca apagados — estorno marca voided)
-- ---------------------------------------------------------------------
create type public.payment_method as enum ('pix', 'dinheiro', 'credito', 'debito', 'outros');

create table public.payments (
  id              uuid primary key default gen_random_uuid(),
  session_id      uuid not null references public.sessions(id) on delete restrict,
  patient_id      uuid not null references public.patients(id) on delete restrict,
  amount          numeric(10,2) not null check (amount > 0),
  method          public.payment_method not null,
  paid_at         timestamptz not null default now(),
  notes           text,
  voided          boolean not null default false,
  void_reason     text,
  voided_at       timestamptz,
  created_by      uuid default auth.uid(),
  created_by_name text default public.current_staff_name(),
  created_at      timestamptz not null default now()
);
create index payments_session_idx on public.payments (session_id);
create index payments_paid_idx on public.payments (paid_at desc) where not voided;

create or replace function public.session_paid(p_session uuid)
returns numeric language sql stable set search_path = '' as $$
  select coalesce(sum(amount), 0) from public.payments where session_id = p_session and not voided
$$;

create or replace function public.payments_guard()
returns trigger language plpgsql set search_path = '' as $$
declare
  charged numeric;
  paid numeric;
begin
  if tg_op = 'UPDATE' then
    -- Só é permitido estornar (uma vez), com motivo
    if old.voided then
      raise exception 'Pagamento já estornado' using errcode = '22023';
    end if;
    if (to_jsonb(new) - array['voided','void_reason','voided_at'])
       is distinct from (to_jsonb(old) - array['voided','void_reason','voided_at'])
       or not new.voided then
      raise exception 'Pagamentos não podem ser editados; estorne e registre outro' using errcode = '22023';
    end if;
    if coalesce(trim(new.void_reason), '') = '' then
      raise exception 'Informe o motivo do estorno' using errcode = '22023';
    end if;
    new.voided_at := now();
    return new;
  end if;

  select s.amount_charged, s.patient_id into charged, new.patient_id
  from public.sessions s where s.id = new.session_id for update;
  paid := public.session_paid(new.session_id);
  if paid + new.amount > charged then
    raise exception 'Pagamento maior que o saldo pendente (saldo: %)',
      public.fmt_brl(charged - paid) using errcode = '22023';
  end if;
  new.voided := false;
  new.void_reason := null;
  new.voided_at := null;
  return new;
end $$;

create trigger payments_guard before insert or update on public.payments
  for each row execute function public.payments_guard();

create or replace function public.payments_events()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  label text := case new.method when 'pix' then 'Pix' when 'dinheiro' then 'Dinheiro'
    when 'credito' then 'Cartão de crédito' when 'debito' then 'Cartão de débito' else 'Outros' end;
begin
  if tg_op = 'INSERT' then
    perform public.add_patient_event(new.patient_id, 'pagamento', 'Pagamento registrado',
      public.fmt_brl(new.amount) || ' — ' || label, new.session_id::text);
  elsif new.voided and not old.voided then
    perform public.add_patient_event(new.patient_id, 'pagamento', 'Pagamento estornado',
      public.fmt_brl(new.amount) || ' — ' || new.void_reason, new.session_id::text);
  end if;
  return new;
end $$;

create trigger payments_events after insert or update on public.payments
  for each row execute function public.payments_events();

create trigger payments_audit after update on public.payments
  for each row execute function public.audit_row_update();

-- Atendimento: valor cobrado não pode ficar abaixo do já recebido;
-- paciente não muda; vínculo com agenda conclui o agendamento.
create or replace function public.sessions_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.patient_id <> old.patient_id then
      raise exception 'Não é possível trocar a paciente do atendimento' using errcode = '22023';
    end if;
    if new.amount_charged < public.session_paid(new.id) then
      raise exception 'O valor cobrado não pode ser menor que o já recebido (%)',
        public.fmt_brl(public.session_paid(new.id)) using errcode = '22023';
    end if;
    new.created_by := old.created_by;
    new.created_by_name := old.created_by_name;
    new.created_at := old.created_at;
  end if;
  if new.appointment_id is not null and not exists (
       select 1 from public.appointments a
       where a.id = new.appointment_id and a.patient_id = new.patient_id) then
    raise exception 'O agendamento não pertence a esta paciente' using errcode = '22023';
  end if;
  return new;
end $$;

create trigger sessions_guard before insert or update on public.sessions
  for each row execute function public.sessions_guard();

create or replace function public.sessions_after()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.appointment_id is not null
     and (tg_op = 'INSERT' or new.appointment_id is distinct from old.appointment_id) then
    update public.appointments set status = 'concluido'
    where id = new.appointment_id and status <> 'concluido';
  end if;
  if tg_op = 'INSERT' then
    perform public.add_patient_event(new.patient_id, 'atendimento', 'Atendimento registrado',
      new.procedure_name || ' — ' || public.fmt_brl(new.amount_charged), new.id::text);
  elsif to_jsonb(new) - 'updated_at' is distinct from to_jsonb(old) - 'updated_at' then
    perform public.add_patient_event(new.patient_id, 'atendimento', 'Atendimento atualizado',
      new.procedure_name, new.id::text);
  end if;
  return new;
end $$;

create trigger sessions_after after insert or update on public.sessions
  for each row execute function public.sessions_after();

create view public.session_balances with (security_invoker = true) as
select s.id as session_id, s.patient_id, p.full_name as patient_name,
       s.procedure_name, s.performed_at, s.amount_charged as charged,
       coalesce(sum(pay.amount) filter (where not pay.voided), 0)::numeric(10,2) as paid,
       (s.amount_charged - coalesce(sum(pay.amount) filter (where not pay.voided), 0))::numeric(10,2) as pending
from public.sessions s
join public.patients p on p.id = s.patient_id
left join public.payments pay on pay.session_id = s.id
group by s.id, p.full_name;

-- ---------------------------------------------------------------------
-- DESPESAS
-- ---------------------------------------------------------------------
create table public.expenses (
  id              uuid primary key default gen_random_uuid(),
  description     text not null check (length(trim(description)) >= 2),
  category        text,
  amount          numeric(10,2) not null check (amount > 0),
  spent_on        date not null default (now() at time zone 'America/Sao_Paulo')::date,
  method          public.payment_method,
  notes           text,
  voided          boolean not null default false,
  void_reason     text,
  created_by      uuid default auth.uid(),
  created_by_name text default public.current_staff_name(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index expenses_spent_idx on public.expenses (spent_on desc) where not voided;

create trigger expenses_touch before update on public.expenses
  for each row execute function public.touch_updated_at();
create trigger expenses_audit after update on public.expenses
  for each row execute function public.audit_row_update();

-- ---------------------------------------------------------------------
-- RESUMOS
-- ---------------------------------------------------------------------
create or replace function public.finance_summary(p_from date, p_to date)
returns jsonb language sql stable set search_path = '' as $$
  with b as (
    select (p_from::timestamp at time zone 'America/Sao_Paulo') as t0,
           ((p_to + 1)::timestamp at time zone 'America/Sao_Paulo') as t1
  ),
  pay as (select p.* from public.payments p, b
          where not p.voided and p.paid_at >= b.t0 and p.paid_at < b.t1),
  ses as (select s.* from public.sessions s, b
          where s.performed_at >= b.t0 and s.performed_at < b.t1),
  ex as (select e.* from public.expenses e
         where not e.voided and e.spent_on between p_from and p_to)
  select case when not public.is_staff() then null else jsonb_build_object(
    'received', coalesce((select sum(amount) from pay), 0),
    'charged', coalesce((select sum(amount_charged) from ses), 0),
    'sessions_count', (select count(*) from ses),
    'expenses', coalesce((select sum(amount) from ex), 0),
    'pending_total', coalesce((select sum(pending) from public.session_balances where pending > 0), 0),
    'pending_period', coalesce((select sum(sb.pending) from public.session_balances sb
                                join ses on ses.id = sb.session_id where sb.pending > 0), 0),
    'by_method', coalesce((select jsonb_object_agg(method, total)
                           from (select method, sum(amount) total from pay group by method) x), '{}'::jsonb),
    'top_procedures', coalesce((select jsonb_agg(jsonb_build_object('name', procedure_name, 'count', c, 'total', t)
                                                 order by c desc, t desc)
                                from (select procedure_name, count(*) c, sum(amount_charged) t
                                      from ses group by procedure_name
                                      order by c desc, t desc limit 8) x), '[]'::jsonb),
    'daily', coalesce((select jsonb_agg(jsonb_build_object('day', d, 'received', r) order by d)
                       from (select (paid_at at time zone 'America/Sao_Paulo')::date d, sum(amount) r
                             from pay group by 1) x), '[]'::jsonb)
  ) end
$$;

create or replace function public.dashboard_stats()
returns jsonb language sql stable set search_path = '' as $$
  with t as (
    select (now() at time zone 'America/Sao_Paulo')::date as today
  ), b as (
    select (today::timestamp at time zone 'America/Sao_Paulo') as d0,
           ((today + 1)::timestamp at time zone 'America/Sao_Paulo') as d1,
           (date_trunc('month', today)::timestamp at time zone 'America/Sao_Paulo') as m0
    from t
  )
  select case when not public.is_staff() then null else jsonb_build_object(
    'total_patients', (select count(*) from public.patients),
    'patients_this_month', (select count(*) from public.patients, b where created_at >= b.m0),
    'anamneses_draft', (select count(*) from public.anamneses where status = 'rascunho'),
    'anamneses_done', (select count(*) from public.anamneses where status <> 'rascunho'),
    'appointments_today', (select count(*) from public.appointments a, b
        where a.starts_at >= b.d0 and a.starts_at < b.d1 and a.status not in ('cancelado', 'nao_compareceu')),
    'sessions_today', (select count(*) from public.sessions s, b
        where s.performed_at >= b.d0 and s.performed_at < b.d1),
    'received_today', coalesce((select sum(amount) from public.payments p, b
        where not p.voided and p.paid_at >= b.d0 and p.paid_at < b.d1), 0),
    'received_month', coalesce((select sum(amount) from public.payments p, b
        where not p.voided and p.paid_at >= b.m0), 0),
    'pending_total', coalesce((select sum(pending) from public.session_balances where pending > 0), 0)
  ) end
$$;

-- ---------------------------------------------------------------------
-- RLS e privilégios
-- ---------------------------------------------------------------------
alter table public.procedures   enable row level security;
alter table public.appointments enable row level security;
alter table public.sessions     enable row level security;
alter table public.payments     enable row level security;
alter table public.expenses     enable row level security;

create policy procedures_all_select on public.procedures for select to authenticated using (public.is_staff());
create policy procedures_insert on public.procedures for insert to authenticated with check (public.is_staff());
create policy procedures_update on public.procedures for update to authenticated using (public.is_staff()) with check (public.is_staff());

create policy appointments_select on public.appointments for select to authenticated using (public.is_staff());
create policy appointments_insert on public.appointments for insert to authenticated with check (public.is_staff());
create policy appointments_update on public.appointments for update to authenticated using (public.is_staff()) with check (public.is_staff());

create policy sessions_select on public.sessions for select to authenticated using (public.is_staff());
create policy sessions_insert on public.sessions for insert to authenticated with check (public.is_staff());
create policy sessions_update on public.sessions for update to authenticated using (public.is_staff()) with check (public.is_staff());

create policy payments_select on public.payments for select to authenticated using (public.is_staff());
create policy payments_insert on public.payments for insert to authenticated with check (public.is_staff());
create policy payments_update on public.payments for update to authenticated using (public.is_staff()) with check (public.is_staff());

create policy expenses_select on public.expenses for select to authenticated using (public.is_staff());
create policy expenses_insert on public.expenses for insert to authenticated with check (public.is_staff());
create policy expenses_update on public.expenses for update to authenticated using (public.is_staff()) with check (public.is_staff());

revoke all on public.procedures, public.appointments, public.sessions, public.payments,
              public.expenses, public.session_balances from anon;
revoke delete, truncate on public.procedures, public.appointments, public.sessions,
              public.payments, public.expenses from authenticated;
grant select, insert, update on public.procedures, public.appointments, public.sessions,
              public.payments, public.expenses to authenticated;
grant select on public.session_balances to authenticated;

revoke execute on function public.finance_summary(date, date) from public, anon;
grant execute on function public.finance_summary(date, date) to authenticated;
revoke execute on function public.dashboard_stats() from public, anon;
grant execute on function public.dashboard_stats() to authenticated;


-- >>>>>>>>>>>>>>>>>>>> 0003_fotos.sql <<<<<<<<<<<<<<<<<<<<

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


-- >>>>>>>>>>>>>>>>>>>> 0004_seguranca.sql <<<<<<<<<<<<<<<<<<<<

-- =====================================================================
-- Ajustes de segurança apontados pelo Security Advisor do Supabase.
-- Rodar DEPOIS de 0001, 0002 e 0003.
-- =====================================================================
alter function public.forbid_change() set search_path = '';
alter function public.touch_updated_at() set search_path = '';
alter function public.validate_anamnesis_answers(jsonb) set search_path = '';
alter function public.anamneses_before_update() set search_path = '';
alter function public.anamneses_before_insert() set search_path = '';
alter function public.appointments_guard() set search_path = '';
alter function public.fmt_brl(numeric) set search_path = '';
alter function public.appointment_status_label(public.appointment_status) set search_path = '';

-- funções de trigger não são chamáveis pela API
revoke execute on function public.handle_new_user() from public, anon, authenticated;
revoke execute on function public.audit_row_update() from public, anon, authenticated;
revoke execute on function public.anamneses_after_update() from public, anon, authenticated;
revoke execute on function public.patients_after_insert() from public, anon, authenticated;
revoke execute on function public.patient_notes_after_insert() from public, anon, authenticated;
revoke execute on function public.appointments_events() from public, anon, authenticated;
revoke execute on function public.payments_events() from public, anon, authenticated;
revoke execute on function public.sessions_after() from public, anon, authenticated;
revoke execute on function public.photo_consents_events() from public, anon, authenticated;
revoke execute on function public.patient_photos_events() from public, anon, authenticated;

-- consulta de autorização só responde para a equipe
create or replace function public.has_photo_consent(p_patient uuid, p_kind public.photo_consent_kind)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_staff() and coalesce((
    select granted from public.photo_consents
    where patient_id = p_patient and kind = p_kind
    order by recorded_at desc limit 1
  ), false)
$$;

-- usadas pelas regras de acesso (RLS): só usuários logados, nunca visitantes
revoke execute on function public.is_staff() from public, anon;
revoke execute on function public.current_staff_name() from public, anon;
revoke execute on function public.has_photo_consent(uuid, public.photo_consent_kind) from public, anon;
grant execute on function public.is_staff() to authenticated;
grant execute on function public.current_staff_name() to authenticated;
grant execute on function public.has_photo_consent(uuid, public.photo_consent_kind) to authenticated;


-- >>>>>>>>>>>>>>>>>>>> 0005_keepalive.sql <<<<<<<<<<<<<<<<<<<<

-- Chamada pela tarefa agendada do GitHub (.github/workflows/manter-banco-ativo.yml)
-- a cada 3 dias para o projeto no plano grátis não pausar por inatividade.
-- Só devolve a hora do servidor; não lê nenhuma tabela.
create or replace function public.keepalive()
returns timestamptz
language sql stable
set search_path = ''
as $$ select now() $$;

revoke execute on function public.keepalive() from public;
grant execute on function public.keepalive() to anon, authenticated;
