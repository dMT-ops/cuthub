-- Dados fictícios isolados na transação, com as contas do seed local.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(15);

CREATE TEMP TABLE cenario AS
SELECT gen_random_uuid() AS reserva, gen_random_uuid() AS pendente,
       gen_random_uuid() AS passada, gen_random_uuid() AS iniciada,
       gen_random_uuid() AS profissional, gen_random_uuid() AS servico,
       c.id AS cliente, c.usuario_id, c.barbearia_id,
       (SELECT id FROM auth.users WHERE email = 'barbeiro@cuthub.com') AS profissional_usuario,
       (SELECT id FROM auth.users WHERE email = 'ownerb@cuthub.com') AS outro_usuario,
       -- O feriado geral da 00008 termina 11 dias após o seed.
       date_trunc('day', now(), 'America/Sao_Paulo') + interval '14 days 13 hours' AS inicio
  FROM cliente c JOIN auth.users u ON u.id = c.usuario_id
 WHERE u.email = 'cliente@cuthub.com'
   AND c.barbearia_id = 'b1b1b1b1-e5f6-7a8b-9c0d-1e2f3a4b5c6d';

INSERT INTO profissional (id, nome, barbearia_id, usuario_id)
SELECT profissional, 'Profissional 15.1', barbearia_id, profissional_usuario FROM cenario;
INSERT INTO servico (id, nome, barbearia_id, preco, duracao_minutos)
SELECT servico, 'Corte fictício 15.1', barbearia_id, 50, 30 FROM cenario;
INSERT INTO horario_trabalho (barbearia_id, profissional_id, dia_semana, hora_inicio, hora_fim)
SELECT barbearia_id, profissional, extract(dow FROM inicio AT TIME ZONE 'America/Sao_Paulo')::int, '09:00', '18:00'
  FROM cenario;

INSERT INTO agendamento (id, barbearia_id, cliente_id, profissional_id, status, data_hora, data_hora_fim)
SELECT linha.id, t.barbearia_id, t.cliente, t.profissional, linha.status::status_agendamento,
       linha.inicio, linha.inicio + interval '30 minutes'
  FROM cenario t CROSS JOIN LATERAL (VALUES
    (t.reserva, 'confirmado', t.inicio),
    (t.pendente, 'pendente', now() + interval '80 minutes'),
    (t.passada, 'confirmado', now() - interval '1 day'),
    (t.iniciada, 'em_atendimento', now() + interval '4 hours')
  ) AS linha(id, status, inicio);
INSERT INTO agendamento_servico (agendamento_id, servico_id, preco_cobrado)
SELECT reserva, servico, 42 FROM cenario;

SELECT ok(NOT has_function_privilege('anon', 'public.cancelar_agendamento_do_cliente(uuid,timestamptz)', 'EXECUTE'),
          'A operação exige sessão');
GRANT SELECT ON cenario TO authenticated;
SELECT set_config('request.jwt.claim.sub', outro_usuario::text, true) FROM cenario;
SET LOCAL ROLE authenticated;
SELECT is((SELECT count(*) FROM meus_agendamentos, cenario WHERE id = reserva), 0::bigint, 'Outra conta não vê a reserva');
SELECT throws_ok('SELECT cancelar_agendamento_do_cliente(reserva, inicio) FROM cenario', 'PT404',
                 'Agendamento não encontrado', 'Outra conta não pode cancelar');

SELECT set_config('request.jwt.claim.sub', usuario_id::text, true) FROM cenario;
SELECT is((SELECT servicos_registrados FROM meus_agendamentos, cenario WHERE id = reserva),
          '[{"nome":"Corte fictício 15.1","preco_cobrado":42}]'::jsonb, 'Preço registrado difere do catálogo atual');
SELECT throws_ok('SELECT cancelar_agendamento_do_cliente(reserva, inicio - interval ''1 hour'') FROM cenario',
                 'PT409', 'O horário mudou. Confira a reserva atualizada.', 'Horário desatualizado é rejeitado');
SELECT throws_ok('SELECT cancelar_agendamento_do_cliente(passada, now() - interval ''1 day'') FROM cenario',
                 'PT409', 'Este agendamento não pode mais ser cancelado.', 'Horário passado é rejeitado');
SELECT throws_ok('SELECT cancelar_agendamento_do_cliente(iniciada, now() + interval ''4 hours'') FROM cenario',
                 'PT409', 'Este agendamento não pode mais ser cancelado.', 'Atendimento iniciado não pode ser cancelado');

RESET ROLE;
SELECT * FROM enviar_lembretes_de_agendamento();
SELECT is((SELECT count(*) FROM notificacao, cenario WHERE agendamento_id = pendente
             AND tipo IN ('lembrete_24h', 'lembrete_2h')), 0::bigint, 'Pedido pendente não recebe lembrete de comparecimento');
SET LOCAL ROLE authenticated;

SELECT lives_ok('SELECT cancelar_agendamento_do_cliente(pendente, now() + interval ''80 minutes'') FROM cenario',
                'Cliente cancela a própria solicitação pendente');
SELECT lives_ok('SELECT cancelar_agendamento_do_cliente(reserva, inicio) FROM cenario', 'Cliente cancela o horário confirmado');
SELECT lives_ok('SELECT cancelar_agendamento_do_cliente(reserva, inicio) FROM cenario', 'Reenvio do cancelamento é seguro');
SELECT is((SELECT status::text FROM meus_agendamentos, cenario WHERE id = reserva AND data_hora = inicio),
          'cancelado', 'Histórico mantém a mesma reserva e horário');
RESET ROLE;
SELECT is((SELECT cancelado_por::text FROM agendamento, cenario WHERE id = reserva), 'cliente', 'Histórico identifica a origem');
SELECT is((SELECT count(*) FROM notificacao, cenario WHERE agendamento_id = reserva
             AND tipo = 'agendamento_cancelado' AND notificacao.usuario_id = profissional_usuario),
          1::bigint, 'O profissional recebe um aviso mesmo após reenvio');

SELECT set_config('request.jwt.claim.sub', outro_usuario::text, true) FROM cenario;
SET LOCAL ROLE authenticated;
SELECT ok((SELECT agendar_com_oferta(gen_random_uuid(), barbearia_id, profissional, ARRAY[servico], inicio,
    jsonb_build_object(servico::text, jsonb_build_object('precoCentavos', 5000, 'duracaoMinutos', 30))) IS NOT NULL
  FROM cenario), 'Uma segunda conta consegue reservar a vaga liberada');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
