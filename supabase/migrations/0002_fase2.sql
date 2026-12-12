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
