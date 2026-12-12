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
