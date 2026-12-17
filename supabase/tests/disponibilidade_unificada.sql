-- Executar no Supabase local com o seed de desenvolvimento.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(18);

CREATE TEMP TABLE pedido_teste AS
SELECT gen_random_uuid() AS tentativa_id, gen_random_uuid() AS profissional_id,
       c.barbearia_id, c.usuario_id, c.id AS cliente_id, gen_random_uuid() AS servico_id,
       -- O feriado geral da 00008 termina 11 dias após o seed.
       ((now() AT TIME ZONE 'America/Manaus')::date + 14 + time '22:15')
         AT TIME ZONE 'America/Manaus' AS inicio
  FROM cliente c JOIN auth.users u ON u.id = c.usuario_id
 WHERE u.email = 'cliente@cuthub.com'
   AND c.barbearia_id = 'b1b1b1b1-e5f6-7a8b-9c0d-1e2f3a4b5c6d'
 LIMIT 1;

INSERT INTO profissional (id, barbearia_id, nome)
SELECT profissional_id, barbearia_id, 'Profissional de teste' FROM pedido_teste;

INSERT INTO horario_trabalho (barbearia_id, profissional_id, dia_semana, hora_inicio, hora_fim)
SELECT barbearia_id, profissional_id,
       extract(dow FROM inicio AT TIME ZONE 'America/Manaus')::int,
       '21:00', '23:00'
  FROM pedido_teste;

INSERT INTO servico (id, barbearia_id, nome, preco, duracao_minutos)
SELECT servico_id, barbearia_id, 'Serviço de teste', 45, 45 FROM pedido_teste;

UPDATE barbearia SET fuso_horario = 'America/Manaus' WHERE id = (SELECT barbearia_id FROM pedido_teste);
UPDATE horario_trabalho SET status_aprovacao = 'pendente' WHERE profissional_id = (SELECT profissional_id FROM pedido_teste);
GRANT SELECT ON pedido_teste TO authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', (SELECT usuario_id::text FROM pedido_teste), true);
END;
$$;
SET LOCAL ROLE authenticated;

CREATE FUNCTION pg_temp.reservar(deslocamento interval) RETURNS uuid
LANGUAGE sql AS $$
  SELECT public.agendar_com_oferta(gen_random_uuid(), barbearia_id, profissional_id,
    ARRAY[servico_id], inicio + deslocamento,
    jsonb_build_object(servico_id::text, jsonb_build_object('precoCentavos', 4500, 'duracaoMinutos', 45)))
  FROM pedido_teste
$$;
SELECT throws_ok($$SELECT pg_temp.reservar('0')$$, 'PT409', 'Horario indisponivel nesta barbearia',
  'Escala pendente não autoriza reserva');
RESET ROLE;
UPDATE horario_trabalho SET status_aprovacao = 'aprovado' WHERE profissional_id = (SELECT profissional_id FROM pedido_teste);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT pg_temp.reservar('75 minutes')$$, 'PT409', 'Horario indisponivel nesta barbearia',
  'Fim no dia seguinte não cabe na jornada');
SELECT throws_ok($$SELECT pg_temp.reservar('-5 minutes')$$, 'PT409', 'Horario indisponivel nesta barbearia',
  'Início fora do passo da grade');

SELECT throws_ok($$SELECT horarios_do_balcao(barbearia_id, profissional_id,
  (inicio AT TIME ZONE 'America/Manaus')::date, 45) FROM pedido_teste$$,
  '42501', 'Agenda indisponivel', 'Cliente não consulta a grade interna');
SELECT ok(NOT has_function_privilege('authenticated',
  'public.agendar_como_cliente(uuid,uuid,uuid[],timestamptz,text)', 'EXECUTE')
  AND NOT has_function_privilege('authenticated',
  'public.agendar_com_tentativa(uuid,uuid,uuid,uuid[],timestamptz,text)', 'EXECUTE'),
  'A confirmação requer a oferta exibida');
RESET ROLE;
INSERT INTO bloqueio (barbearia_id, profissional_id, data_hora_inicio, data_hora_fim, status_aprovacao)
SELECT barbearia_id, NULL, inicio - interval '1 hour', inicio, 'aprovado'::status_aprovacao FROM pedido_teste
UNION ALL
SELECT barbearia_id, profissional_id, inicio, inicio + interval '1 hour', 'pendente' FROM pedido_teste;
GRANT SELECT ON pedido_teste TO anon;
SET LOCAL ROLE anon;
SELECT is((SELECT horarios_para_reservar(profissional_id, (inicio AT TIME ZONE 'America/Manaus')::date, 45)
  FROM pedido_teste), (SELECT ARRAY[inicio] FROM pedido_teste),
  'Grade anônima em Manaus permite encostar no bloqueio e terminar no fechamento');
SELECT is((SELECT horarios_para_reservar(profissional_id, (inicio AT TIME ZONE 'America/Manaus')::date, 46)
  FROM pedido_teste), ARRAY[]::timestamptz[], 'Um minuto a mais não cabe');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT pg_temp.reservar('-45 minutes')$$, 'PT409', 'Horario indisponivel nesta barbearia',
  'Bloqueio geral aprovado impede a confirmação');
RESET ROLE;
UPDATE bloqueio SET status_aprovacao = 'aprovado' WHERE profissional_id = (SELECT profissional_id FROM pedido_teste);
SET LOCAL ROLE authenticated;
SELECT throws_ok($$SELECT pg_temp.reservar('0')$$, 'PT409', 'Horario indisponivel nesta barbearia',
  'Bloqueio individual aprovado depois da consulta impede a gravação');
RESET ROLE;
UPDATE bloqueio SET status_aprovacao = 'pendente' WHERE profissional_id = (SELECT profissional_id FROM pedido_teste);
SET LOCAL ROLE authenticated;
SELECT lives_ok($$SELECT pg_temp.reservar('0')$$, 'Bloqueio pendente não impede a gravação');
SELECT throws_ok($$SELECT pg_temp.reservar('0')$$, '23P01', NULL,
  'Outra tentativa não ocupa a mesma vaga');
SELECT is((SELECT horarios_para_reservar(profissional_id, (inicio AT TIME ZONE 'America/Manaus')::date, 45)
  FROM pedido_teste), ARRAY[]::timestamptz[], 'Vaga reservada sai da grade');
RESET ROLE;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', (SELECT u.id::text FROM usuario_perfil u
    JOIN pedido_teste t ON t.barbearia_id = u.barbearia_id WHERE u.tipo = 'owner' LIMIT 1), true);
END;
$$;
SET LOCAL ROLE authenticated;
SELECT is((SELECT h.horarios FROM pedido_teste t CROSS JOIN LATERAL
  horarios_do_balcao(t.barbearia_id, t.profissional_id, (t.inicio AT TIME ZONE 'America/Manaus')::date, 45) h),
  ARRAY[]::timestamptz[], 'O balcão vê a mesma ocupação da grade pública');
UPDATE agendamento SET status = 'confirmado' WHERE profissional_id = (SELECT profissional_id FROM pedido_teste);
SELECT is((SELECT h.horarios FROM pedido_teste t JOIN agendamento a USING (profissional_id)
  CROSS JOIN LATERAL horarios_do_balcao(t.barbearia_id, t.profissional_id,
  (t.inicio AT TIME ZONE 'America/Manaus')::date, 15, a.id) h),
  (SELECT ARRAY[inicio] FROM pedido_teste), 'Ao mover, o balcão preserva a duração e desconta a própria vaga');
SELECT throws_ok($$UPDATE agendamento SET data_hora = data_hora - interval '1 hour',
  data_hora_fim = data_hora_fim - interval '1 hour' WHERE profissional_id = (SELECT profissional_id FROM pedido_teste)$$,
  'PT409', 'Horário indisponível. Consulte a agenda e escolha outra vaga.', 'Balcão não move para bloqueio aprovado');
SELECT is((SELECT data_hora FROM agendamento WHERE profissional_id = (SELECT profissional_id FROM pedido_teste)),
  (SELECT inicio FROM pedido_teste), 'Recusa mantém horário original');
SELECT throws_ok($$INSERT INTO agendamento (barbearia_id, profissional_id, cliente_id, data_hora, data_hora_fim)
  SELECT barbearia_id, profissional_id, cliente_id, inicio + interval '1 hour', inicio + interval '2 hours'
  FROM pedido_teste$$, 'PT409', 'Horário indisponível. Consulte a agenda e escolha outra vaga.',
  'Balcão não cria atendimento fora da jornada');
SELECT lives_ok($$INSERT INTO agendamento (barbearia_id, profissional_id, cliente_id, data_hora, data_hora_fim)
  SELECT barbearia_id, profissional_id, cliente_id, inicio - interval '75 minutes', inicio - interval '1 hour'
  FROM pedido_teste$$, 'Balcão cria atendimento antes do bloqueio');
SELECT * FROM finish();
ROLLBACK;
