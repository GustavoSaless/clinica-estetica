\set ON_ERROR_STOP 0
insert into auth.users(id,email,raw_user_meta_data) values ('11111111-1111-1111-1111-111111111111','ana@c.com','{"display_name":"Ana"}');
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
insert into patients(full_name) values ('Mariana Souza'),('Julia Lima');
insert into procedures(name,default_price,default_duration_min) values ('Limpeza de pele',150,60),('Peeling químico',200,45);
\echo '--- procedimento duplicado c/ acento (falha)'
insert into procedures(name) values ('LIMPEZA DE PELE');
\echo '--- agenda'
insert into appointments(patient_id,procedure_name,starts_at,ends_at) select id,'Limpeza de pele','2026-12-14 10:00-03','2026-12-14 11:00-03' from patients where full_name='Mariana Souza';
\echo '--- conflito (falha)'
insert into appointments(patient_id,procedure_name,starts_at,ends_at) select id,'Peeling químico','2026-12-14 10:30-03','2026-12-14 11:15-03' from patients where full_name='Julia Lima';
\echo '--- encostado (ok)'
insert into appointments(patient_id,procedure_name,starts_at,ends_at) select id,'Peeling químico','2026-12-14 11:00-03','2026-12-14 11:45-03' from patients where full_name='Julia Lima';
\echo '--- cancela Julia e agenda no horario dela outra (ok)'
update appointments set status='cancelado' where procedure_name='Peeling químico';
insert into appointments(patient_id,procedure_name,starts_at,ends_at) select id,'Peeling químico','2026-12-14 11:00-03','2026-12-14 11:30-03' from patients where full_name='Mariana Souza';
\echo '--- remarcar'
update appointments set starts_at='2026-12-15 14:00-03', ends_at='2026-12-15 15:00-03' where procedure_name='Limpeza de pele';
\echo '--- atendimento vinculado conclui agendamento'
insert into sessions(patient_id,appointment_id,procedure_name,amount_charged,performed_at) select patient_id,id,procedure_name,430,'2026-12-15 14:10-03' from appointments where procedure_name='Limpeza de pele';
select status from appointments where procedure_name='Limpeza de pele';
\echo '--- pagamentos parciais'
insert into payments(session_id,amount,method,paid_at) select id,200,'pix','2026-12-15 15:00-03' from sessions;
insert into payments(session_id,amount,method,paid_at) select id,100,'dinheiro','2026-12-15 15:05-03' from sessions;
\echo '--- pagar mais que saldo (falha)'
insert into payments(session_id,amount,method) select id,200,'pix' from sessions;
select charged,paid,pending,patient_name from session_balances;
\echo '--- editar pagamento (falha) / estornar sem motivo (falha) / estornar (ok)'
update payments set amount=50 where method='dinheiro';
update payments set voided=true where method='dinheiro';
update payments set voided=true, void_reason='Lançado em duplicidade' where method='dinheiro';
update payments set voided=false, void_reason=null where method='dinheiro';
select charged,paid,pending from session_balances;
\echo '--- baixar cobrado abaixo do pago (falha)'
update sessions set amount_charged=150;
update sessions set amount_charged=400, region='Rosto';
insert into expenses(description,amount,spent_on) values ('Ácido hialurônico',120,'2026-12-10'),('Aluguel',1500,'2026-12-05');
select jsonb_pretty(finance_summary('2026-12-01','2026-12-31'));
select kind,title,description from patient_events where kind<>'cadastro' order by id;
select count(*) audit_rows from audit_log;
\echo '--- apagar (falha)'
delete from payments; delete from sessions;
