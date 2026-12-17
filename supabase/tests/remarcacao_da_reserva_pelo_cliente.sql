BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(15);

CREATE TEMP TABLE cenario AS
SELECT gen_random_uuid() AS reserva, gen_random_uuid() AS profissional,
       gen_random_uuid() AS servico, c.id AS cliente, c.usuario_id, c.barbearia_id,
       (SELECT id FROM auth.users WHERE email = 'barbeiro@cuthub.com') AS profissional_usuario,
       (SELECT id FROM auth.users WHERE email = 'ownerb@cuthub.com') AS outro_usuario,
       -- O feriado geral da 00008 termina 11 dias após o seed.
       (date_trunc('day', now() AT TIME ZONE 'America/Manaus') + interval '14 days 10 hours')
          AT TIME ZONE 'America/Manaus' AS inicio
  FROM cliente c JOIN auth.users u ON u.id = c.usuario_id
 WHERE u.email = 'cliente@cuthub.com'
   AND c.barbearia_id = 'b1b1b1b1-e5f6-7a8b-9c0d-1e2f3a4b5c6d';

UPDATE barbearia SET fuso_horario = 'America/Manaus' WHERE id = (SELECT barbearia_id FROM cenario);
INSERT INTO profissional (id, nome, barbearia_id, usuario_id)
SELECT profissional, 'Profissional 15.2', barbearia_id, profissional_usuario FROM cenario;
INSERT INTO servico (id, nome, barbearia_id, preco, duracao_minutos)
SELECT servico, 'Corte fictício 15.2', barbearia_id, 50, 30 FROM cenario;
INSERT INTO horario_trabalho (barbearia_id, profissional_id, dia_semana, hora_inicio, hora_fim)
SELECT barbearia_id, profissional, extract(dow FROM inicio AT TIME ZONE 'America/Manaus')::int,
       '09:00', '18:00' FROM cenario;
INSERT INTO agendamento (id, barbearia_id, cliente_id, profissional_id, status, data_hora, data_hora_fim)
SELECT reserva, barbearia_id, cliente, profissional, 'pendente', inicio, inicio + interval '30 minutes' FROM cenario;
INSERT INTO agendamento_servico (agendamento_id, servico_id, preco_cobrado)
SELECT reserva, servico, 42 FROM cenario;

SELECT ok(NOT has_function_privilege('anon', 'public.remarcar_agendamento_do_cliente(uuid,timestamptz,timestamptz)', 'EXECUTE'),
          'A remarcação exige sessão');
GRANT SELECT ON cenario TO authenticated;
SELECT set_config('request.jwt.claim.sub', outro_usuario::text, true) FROM cenario;
SET LOCAL ROLE authenticated;
SELECT is((SELECT horarios_para_remarcar(reserva, (inicio AT TIME ZONE 'America/Manaus')::date) FROM cenario),
          ARRAY[]::timestamptz[], 'Outra conta não consulta a grade vinculada à reserva');
SELECT throws_ok('SELECT remarcar_agendamento_do_cliente(reserva, inicio, inicio + interval ''1 hour'') FROM cenario',
                 'PT404', 'Agendamento não encontrado', 'Outra conta não pode transferir a reserva');
SELECT set_config('request.jwt.claim.sub', usuario_id::text, true) FROM cenario;
SELECT ok((SELECT inicio + interval '1 hour' = ANY(horarios_para_remarcar(reserva, (inicio AT TIME ZONE 'America/Manaus')::date))
             FROM cenario), 'A vaga de destino aparece antes da disputa');
SELECT ok((SELECT inicio + interval '15 minutes' = ANY(horarios_para_remarcar(reserva, (inicio AT TIME ZONE 'America/Manaus')::date))
             FROM cenario), 'A reserva atual pode ser deslocada em 15 minutos');

SELECT set_config('request.jwt.claim.sub', outro_usuario::text, true) FROM cenario;
SELECT ok((SELECT agendar_com_oferta(gen_random_uuid(), barbearia_id, profissional, ARRAY[servico], inicio + interval '1 hour',
    jsonb_build_object(servico::text, jsonb_build_object('precoCentavos', 5000, 'duracaoMinutos', 30))) IS NOT NULL
  FROM cenario), 'Outra conta ocupa a vaga desejada');
SELECT set_config('request.jwt.claim.sub', usuario_id::text, true) FROM cenario;
SELECT throws_ok('SELECT remarcar_agendamento_do_cliente(reserva, inicio, inicio + interval ''1 hour'') FROM cenario',
                 'PT409', 'Esse horário não está mais disponível. Seu horário original foi mantido.', 'A vaga ocupada é rejeitada');
SELECT is((SELECT data_hora FROM meus_agendamentos, cenario WHERE id = reserva),
          (SELECT inicio FROM cenario), 'O horário original permanece no mesmo registro');
SELECT throws_ok('SELECT remarcar_agendamento_do_cliente(reserva, inicio, inicio - interval ''2 hours'') FROM cenario',
                 'PT409', 'Esse horário não está mais disponível. Seu horário original foi mantido.', 'O horário fora da jornada é rejeitado');
SELECT lives_ok('SELECT remarcar_agendamento_do_cliente(reserva, inicio, inicio + interval ''2 hours'') FROM cenario',
                'Outra vaga livre permite concluir a remarcação');
SELECT lives_ok('SELECT remarcar_agendamento_do_cliente(reserva, inicio, inicio + interval ''2 hours'') FROM cenario',
                'O reenvio para o destino já gravado é seguro');
SELECT throws_ok('SELECT remarcar_agendamento_do_cliente(reserva, inicio, inicio + interval ''3 hours'') FROM cenario',
                 'PT422', 'O agendamento mudou. Confira o horário atualizado.', 'Uma seleção desatualizada não move a reserva novamente');
SELECT results_eq(
  'SELECT data_hora, data_hora_fim - data_hora, status::text FROM meus_agendamentos, cenario WHERE id = reserva',
  'SELECT inicio + interval ''2 hours'', interval ''30 minutes'', ''pendente''::text FROM cenario',
  'O novo horário mantém o mesmo registro, duração e status');
RESET ROLE;
SELECT is((SELECT preco_cobrado FROM agendamento_servico, cenario WHERE agendamento_id = reserva),
          42::numeric, 'A remarcação preserva o serviço e o preço registrados');
SELECT is((SELECT count(*) FROM notificacao, cenario WHERE agendamento_id = reserva
             AND tipo = 'agendamento_remarcado' AND notificacao.usuario_id = profissional_usuario
             AND mensagem LIKE '%aguarda confirmação%'),
          1::bigint, 'Somente a remarcação gravada gera aviso coerente com o status pendente');
SELECT * FROM finish();
ROLLBACK;
