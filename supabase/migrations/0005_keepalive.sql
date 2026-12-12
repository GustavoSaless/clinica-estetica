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
