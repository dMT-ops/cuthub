-- Cenários com as duas lojas e as contas fictícias do seed. Todas as ações são revertidas.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(36);

CREATE TEMP TABLE contas AS
SELECT split_part(u.email, '@', 1) AS conta, p.id, p.barbearia_id AS loja
FROM auth.users u JOIN usuario_perfil p ON p.id = u.id
WHERE u.email IN ('ownera@cuthub.com','ownerb@cuthub.com','admin@cuthub.com',
                  'cliente@cuthub.com','barbeiro@cuthub.com');
GRANT SELECT ON contas TO authenticated;
CREATE FUNCTION pg_temp.entrar(nome text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', (SELECT id::text FROM contas WHERE conta = nome), true);
END;
$$;
CREATE FUNCTION pg_temp.status_conta(nome text, situacao text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM pg_temp.entrar('admin');
  PERFORM admin_definir_status_usuario((SELECT id FROM contas WHERE conta = nome), situacao, 'Teste local');
  PERFORM pg_temp.entrar(nome);
END;
$$;
SET LOCAL ROLE authenticated;
SELECT pg_temp.entrar('ownera');
SELECT ok(is_owner() AND is_gestor(), 'Proprietário ativo mantém gestão');
SELECT is((SELECT count(*) FROM barbearia), 1::bigint, 'Proprietário lê somente sua loja');
SELECT throws_ok($$SELECT cadastrar_cliente_com_conta(loja, 'Teste') FROM contas WHERE conta='ownerb'$$,
  '42501', NULL, 'Gestão não cadastra clientes em outra loja');
SELECT throws_ok($$SELECT adicionar_gestor('cliente@cuthub.com', NULL, 'gerente', loja) FROM contas WHERE conta='ownerb'$$,
  '42501', NULL, 'Proprietário não concede acesso em outra loja');
SELECT pg_temp.entrar('barbeiro');
SELECT ok(get_profissional_id_do_usuario() IS NOT NULL, 'Profissional ativo mantém sua ficha');
SELECT throws_ok($$SELECT cadastrar_profissional_com_conta(loja, 'Teste') FROM contas WHERE conta='ownera'$$,
  '42501', NULL, 'Profissional não cadastra equipe');
SELECT throws_ok($$SELECT cadastrar_cliente_com_conta(loja, 'Teste') FROM contas WHERE conta='ownera'$$,
  '42501', NULL, 'Profissional não cadastra clientes pela função de gestão');
SELECT pg_temp.status_conta('barbeiro','suspenso');
SELECT ok(get_profissional_id_do_usuario() IS NULL AND get_barbearia_do_usuario() IS NULL,
  'Profissional suspenso perde o escopo da ficha e da loja');
SELECT pg_temp.status_conta('barbeiro','ativo');

SELECT pg_temp.entrar('cliente');
SELECT ok(EXISTS (SELECT 1 FROM meus_agendamentos), 'Cliente ativo consulta histórico');
SELECT pg_temp.status_conta('cliente','suspenso');
SELECT is((SELECT count(*) FROM meus_agendamentos), 0::bigint, 'Suspensão protege a visão do cliente');
SELECT is((SELECT count(*) FROM cliente), 0::bigint, 'Suspensão protege a ficha pessoal');
SELECT throws_ok($$SELECT agendar_com_oferta(gen_random_uuid(),loja,gen_random_uuid(),ARRAY[]::uuid[],
  now(), '{}'::jsonb) FROM contas WHERE conta='ownera'$$, '42501', NULL, 'Suspensão impede confirmar reservas');
SELECT pg_temp.status_conta('cliente','ativo');

SELECT pg_temp.entrar('ownera');
SELECT lives_ok($$SELECT adicionar_gestor('cliente@cuthub.com')$$, 'Proprietário pode adicionar gerente');
SELECT pg_temp.entrar('cliente');
SELECT lives_ok($$SELECT cadastrar_cliente_com_conta(loja, 'Cliente de teste') FROM contas WHERE conta='ownera'$$,
  'Gerente ativo pode cadastrar clientes');
SELECT lives_ok($$SELECT cadastrar_profissional_com_conta(loja, 'Profissional de teste') FROM contas WHERE conta='ownera'$$,
  'Gerente ativo pode cadastrar profissionais');
SELECT throws_ok($$SELECT adicionar_gestor('cliente@cuthub.com')$$, '42501', NULL, 'Gerente não concede acessos');
SELECT pg_temp.status_conta('cliente','suspenso');
SELECT ok(NOT is_gestor() AND NOT EXISTS (SELECT 1 FROM servico), 'Gerente suspenso perde gestão e leitura interna');
SELECT pg_temp.status_conta('cliente','ativo');

SELECT pg_temp.status_conta('ownera','suspenso');
SELECT is((SELECT status::text FROM usuario_perfil), 'suspenso', 'Só o perfil próprio permanece visível');
SELECT ok(NOT is_owner() AND NOT is_gestor() AND get_barbearia_do_usuario() IS NULL, 'Proprietário suspenso perde escopo');
SELECT throws_ok($$SELECT adicionar_gestor('cliente@cuthub.com')$$, '42501', NULL, 'Suspenso não adiciona gestor');
SELECT throws_ok($$SELECT alterar_papel_gestor(id, 'owner') FROM contas WHERE conta='cliente'$$,
  '42501', NULL, 'Suspenso não altera papel');
SELECT throws_ok($$SELECT remover_gestor(id) FROM contas WHERE conta='cliente'$$,
  '42501', NULL, 'Suspenso não remove gestor');
SELECT throws_ok($$SELECT cadastrar_cliente_com_conta(loja, 'Teste') FROM contas WHERE conta='ownera'$$,
  '42501', NULL, 'Suspenso não cadastra cliente');
SELECT throws_ok($$SELECT cadastrar_profissional_com_conta(loja, 'Teste') FROM contas WHERE conta='ownera'$$,
  '42501', NULL, 'Suspenso não cadastra profissional');
SELECT is((SELECT count(*) FROM cliente), 0::bigint, 'Suspensão bloqueia a leitura interna');
SELECT throws_ok($$INSERT INTO cliente (nome, barbearia_id) SELECT 'Teste', loja FROM contas WHERE conta='ownera'$$,
  '42501', NULL, 'A gravação direta também exige conta ativa');
SELECT ok(NOT has_column_privilege('authenticated','public.usuario_perfil','status','UPDATE')
  AND has_column_privilege('authenticated','public.usuario_perfil','nome','UPDATE'), 'Só o nome é editável diretamente');
SELECT ok(NOT has_function_privilege('anon','public.adicionar_gestor(text,text,tipo_usuario,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.criar_notificacao(uuid,text,text,text,text,boolean,uuid)','EXECUTE')
  AND NOT has_function_privilege('authenticated','public.perfil_por_email(text)','EXECUTE'), 'Permissões de funções restritas');
SELECT pg_temp.status_conta('ownera','ativo');
SELECT ok(is_owner() AND EXISTS (SELECT 1 FROM barbearia), 'Reativação restaura o acesso sem recriar vínculos');
SELECT throws_ok($$SELECT remover_gestor(id) FROM contas WHERE conta='barbeiro'$$,
  '42501', NULL, 'A remoção de gestores não altera a ficha de um profissional');
SELECT throws_ok($$SELECT alterar_papel_gestor(id, 'gerente') FROM contas WHERE conta='ownerb'$$,
  '42501', NULL, 'Sem alteração de papéis em outra loja');
SELECT throws_ok($$SELECT remover_gestor(id) FROM contas WHERE conta='ownera'$$,
  '42501', NULL, 'Proprietário não remove a si mesmo');
SELECT lives_ok($$SELECT alterar_papel_gestor(id, 'owner') FROM contas WHERE conta='cliente'$$,
  'Proprietário reativado pode alterar o papel do gestor');
SELECT lives_ok($$SELECT remover_gestor(id) FROM contas WHERE conta='cliente'$$,
  'Proprietário reativado pode remover um gestor');
SELECT pg_temp.entrar('cliente');
SELECT ok(get_barbearia_do_usuario() IS NULL AND NOT is_gestor(), 'Remoção retira o acesso à loja');
SELECT pg_temp.entrar('admin');
SELECT ok(EXISTS (SELECT 1 FROM auditoria_plataforma WHERE alvo_id = (SELECT id FROM contas WHERE conta='ownera')
  AND acao='REATIVAR_USUARIO' AND motivo='Teste local'), 'Reativação deixa registro administrativo');
SELECT * FROM finish();
ROLLBACK;
