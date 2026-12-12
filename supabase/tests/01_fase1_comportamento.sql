\set ON_ERROR_STOP 0
insert into auth.users(id,email,raw_user_meta_data) values
 ('11111111-1111-1111-1111-111111111111','ana@clinica.com','{"display_name":"Ana"}'),
 ('22222222-2222-2222-2222-222222222222','bia@clinica.com','{}');
insert into auth.users(id,email) values ('33333333-3333-3333-3333-333333333333','intruso@x.com');
update public.profiles set active=false where id='33333333-3333-3333-3333-333333333333';
select display_name, active from profiles order by display_name;

set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
\echo '--- cadastro'
insert into patients(full_name,cpf,phone) values ('Mariana Conceição Souza','12345678909','19999998888') returning full_name;
insert into patients(full_name) values ('João Péreira');
\echo '--- CPF duplicado (deve falhar)'
insert into patients(full_name,cpf) values ('Outra','12345678909');
\echo '--- busca sem acento'
select full_name from search_patients('concei');
select full_name from search_patients('PEREIRA');
select full_name from search_patients('%');
\echo '--- busca documento'
select full_name from search_patients_by_document('999.8');
select full_name from search_patients_by_document('12');
\echo '--- ficha criada automaticamente'
select p.full_name, a.status from anamneses a join patients p on p.id=a.patient_id order by 1;
\echo '--- rascunho'
update anamneses set answers='{"1":{"resposta":"sim","detalhe":"dipirona"}}' where patient_id=(select id from patients where cpf='12345678909') returning status;
\echo '--- opcao invalida (deve falhar)'
update anamneses set answers='{"2":{"resposta":"nao_sabe"}}' where patient_id=(select id from patients where cpf='12345678909');
update anamneses set answers='{"32":{"resposta":"sim"}}' where patient_id=(select id from patients where cpf='12345678909');
\echo '--- finalizar'
update anamneses set status='finalizada', answers=answers || '{"18":{"resposta":"nao_sabe"}}' where patient_id=(select id from patients where cpf='12345678909') returning status, finalized_at is not null;
select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
\echo '--- editar depois de finalizada (Bia)'
update anamneses set answers=jsonb_set(answers,'{1,detalhe}','"dipirona e látex"') where patient_id=(select id from patients where cpf='12345678909') returning status;
\echo '--- voltar a rascunho (deve falhar)'
update anamneses set status='rascunho' where patient_id=(select id from patients where cpf='12345678909');
\echo '--- versoes'
select version_number, changed_by_name, previous_status, new_status, previous_answers->'1'->>'detalhe' prev, new_answers->'1'->>'detalhe' new from anamnesis_versions order by version_number;
\echo '--- apagar versao/paciente (deve falhar)'
delete from anamnesis_versions;
delete from patients;
update anamnesis_versions set new_notes='x';
insert into patient_events(patient_id,kind,title) select id,'x','fake' from patients limit 1;
\echo '--- notas + timeline'
insert into patient_notes(patient_id,content) select id,'Prefere horários pela manhã' from patients where cpf='12345678909';
select kind,title,actor_name from patient_events order by id;
\echo '--- edicao cadastro auditada'
update patients set phone='19911112222' where cpf='12345678909';
select table_name, changed_by_name, old_data->>'phone', new_data->>'phone' from audit_log;
select dashboard_stats();
\echo '--- usuario inativo nao ve nada'
select set_config('request.jwt.claim.sub','33333333-3333-3333-3333-333333333333',false);
select count(*) from patients; select count(*) from search_patients('a'); select dashboard_stats();
insert into patients(full_name) values ('Hacker');
\echo '--- anon'
reset role; set role anon;
select count(*) from patients;
