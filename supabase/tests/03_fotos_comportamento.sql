\set ON_ERROR_STOP 0
insert into auth.users(id,email,raw_user_meta_data) values ('11111111-1111-1111-1111-111111111111','ana@c.com','{"display_name":"Ana"}');
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
insert into patients(id,full_name) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','Mariana Souza');
\echo '--- foto sem autorização (falha)'
insert into patient_photos(patient_id,storage_path) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb.jpg');
insert into storage.objects(bucket_id,name) values ('patient-photos','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb.jpg');
\echo '--- autoriza armazenamento (sem divulgação)'
insert into photo_consents(patient_id,kind,granted,declared_by) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','armazenamento',true,'Mariana Souza'),('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','divulgacao',false,'Mariana Souza');
insert into storage.objects(bucket_id,name) values ('patient-photos','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb.jpg');
insert into patient_photos(patient_id,storage_path,procedure_name,session_label,angle) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb.jpg','Limpeza de pele','Inicial','Frente') returning procedure_name;
\echo '--- caminho de outra paciente (falha)'
insert into patient_photos(patient_id,storage_path) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','cccccccc-cccc-cccc-cccc-cccccccccccc/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbc.jpg');
select kind,granted from current_photo_consents order by kind;
\echo '--- arquivar sem motivo (falha) / com motivo / desarquivar (falha)'
update patient_photos set archived=true;
update patient_photos set archived=true, archive_reason='Foto desfocada';
update patient_photos set archived=false;
\echo '--- apagar foto / alterar autorização (falha)'
delete from patient_photos; update photo_consents set granted=true; delete from storage.objects;
\echo '--- revoga armazenamento: nova foto bloqueada'
insert into photo_consents(patient_id,kind,granted,declared_by) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','armazenamento',false,'Mariana Souza');
insert into patient_photos(patient_id,storage_path) values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/dddddddd-dddd-dddd-dddd-dddddddddddd.jpg');
select title from patient_events where kind='foto' order by id;
