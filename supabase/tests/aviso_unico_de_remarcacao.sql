-- Executar no Supabase local com o seed de desenvolvimento.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(4);

-- Um profissional exclusivo do teste evita disputar horários com o seed.
CREATE TEMP TABLE reserva_teste AS
SELECT gen_random_uuid() AS reserva, gen_random_uuid() AS profissional,
       c.id AS cliente, c.barbearia_id, c.usuario_id
  FROM cliente c JOIN auth.users u ON u.id = c.usuario_id
 WHERE u.email = 'cliente@cuthub.com'
   AND c.barbearia_id = 'b1b1b1b1-e5f6-7a8b-9c0d-1e2f3a4b5c6d';

INSERT INTO profissional (id, nome, barbearia_id, usuario_id)
SELECT profissional, 'Profissional de teste', barbearia_id, usuario_id FROM reserva_teste;
INSERT INTO agendamento (id, profissional_id, cliente_id, barbearia_id, status, data_hora, data_hora_fim)
SELECT reserva, profissional, cliente, barbearia_id, 'confirmado', now() + interval '1 day',
       now() + interval '1 day 30 minutes' FROM reserva_teste;

UPDATE agendamento SET data_hora = data_hora + interval '1 hour',
                       data_hora_fim = data_hora_fim + interval '1 hour'
 WHERE id = (SELECT reserva FROM reserva_teste);

SELECT results_eq(
  $$SELECT n.usuario_id, n.link_acao::text FROM notificacao n JOIN reserva_teste t
      ON n.agendamento_id = t.reserva WHERE n.tipo = 'agendamento_remarcado'$$,
  $$SELECT usuario_id, '/minha-conta/agendamentos'::text FROM reserva_teste$$,
  'A mesma conta nos dois papéis recebe só o aviso pessoal'
);

-- Ler a primeira remarcação não pode esconder o horário novo.
UPDATE notificacao SET lida = true WHERE agendamento_id = (SELECT reserva FROM reserva_teste)
 AND tipo = 'agendamento_remarcado';
UPDATE agendamento SET data_hora = data_hora + interval '1 hour',
                       data_hora_fim = data_hora_fim + interval '1 hour'
 WHERE id = (SELECT reserva FROM reserva_teste);

SELECT results_eq(
  $$SELECT lida, link_acao::text FROM notificacao
     WHERE agendamento_id = (SELECT reserva FROM reserva_teste) AND tipo = 'agendamento_remarcado'$$,
  $$VALUES (false, '/minha-conta/agendamentos'::text)$$,
  'A nova remarcação substitui a anterior por um único aviso não lido'
);

-- Agora o profissional da reserva é o dono da barbearia, em conta distinta.
UPDATE profissional SET usuario_id = (SELECT id FROM auth.users WHERE email = 'ownera@cuthub.com')
 WHERE id = (SELECT profissional FROM reserva_teste);
UPDATE agendamento SET data_hora = data_hora + interval '1 hour',
                       data_hora_fim = data_hora_fim + interval '1 hour'
 WHERE id = (SELECT reserva FROM reserva_teste);

CREATE TEMP VIEW avisos_da_reserva AS
SELECT n.usuario_id, n.link_acao::text AS destino
  FROM notificacao n JOIN reserva_teste t ON t.reserva = n.agendamento_id
 WHERE n.tipo = 'agendamento_remarcado';

SELECT bag_eq(
  $$SELECT usuario_id, destino FROM avisos_da_reserva$$,
  $$SELECT id, '/dashboard/agenda'::text FROM auth.users WHERE email = 'ownera@cuthub.com'
    UNION ALL
    SELECT usuario_id, '/minha-conta/agendamentos'::text FROM reserva_teste$$,
  'Contas distintas recebem um aviso cada, com o destino do seu papel'
);

-- O próprio dono remarca em seguida. Seu aviso anterior também deve sair.
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub',
    (SELECT id::text FROM auth.users WHERE email = 'ownera@cuthub.com'), true);
END;
$$;
UPDATE agendamento SET data_hora = data_hora + interval '1 hour',
                       data_hora_fim = data_hora_fim + interval '1 hour'
 WHERE id = (SELECT reserva FROM reserva_teste);

SELECT results_eq(
  $$SELECT usuario_id, destino FROM avisos_da_reserva$$,
  $$SELECT usuario_id, '/minha-conta/agendamentos'::text FROM reserva_teste$$,
  'Quando o profissional remarca, só o cliente mantém um aviso'
);
SELECT * FROM finish();
ROLLBACK;
