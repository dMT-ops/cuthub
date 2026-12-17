-- Executar no Supabase local com o seed de desenvolvimento.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(6);

CREATE TEMP TABLE pedido_teste AS
SELECT gen_random_uuid() AS tentativa_id, gen_random_uuid() AS profissional_id,
       c.barbearia_id, c.usuario_id, gen_random_uuid() AS servico_id,
       -- O feriado geral da 00008 termina 11 dias após o seed.
       ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 14 + time '10:00')
         AT TIME ZONE 'America/Sao_Paulo' AS inicio
  FROM cliente c JOIN auth.users u ON u.id = c.usuario_id
 WHERE u.email = 'cliente@cuthub.com'
   AND c.barbearia_id = 'b1b1b1b1-e5f6-7a8b-9c0d-1e2f3a4b5c6d'
 LIMIT 1;

INSERT INTO profissional (id, barbearia_id, nome)
SELECT profissional_id, barbearia_id, 'Profissional de teste' FROM pedido_teste;

INSERT INTO horario_trabalho (barbearia_id, profissional_id, dia_semana, hora_inicio, hora_fim)
SELECT barbearia_id, profissional_id,
       extract(dow FROM inicio AT TIME ZONE 'America/Sao_Paulo')::int,
       '09:00', '18:00'
  FROM pedido_teste;

INSERT INTO servico (id, barbearia_id, nome, preco, duracao_minutos)
SELECT servico_id, barbearia_id, 'Serviço de teste', 45, 45 FROM pedido_teste;

GRANT SELECT ON pedido_teste TO authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', (SELECT usuario_id::text FROM pedido_teste), true);
END;
$$;
SET LOCAL ROLE authenticated;

SELECT throws_ok($$
  SELECT agendar_com_oferta(tentativa_id, barbearia_id, profissional_id, ARRAY[servico_id], inicio,
    jsonb_build_object(servico_id::text, jsonb_build_object('precoCentavos', 4000, 'duracaoMinutos', 30)))
  FROM pedido_teste
$$, 'PT409', 'Oferta da reserva mudou', 'A oferta anterior exige revisão');

SELECT is((SELECT consultar_tentativa_de_reserva(tentativa_id) FROM pedido_teste),
          NULL::uuid, 'A divergência não registra a tentativa como concluída');

CREATE TEMP TABLE resultado AS
SELECT agendar_com_oferta(tentativa_id, barbearia_id, profissional_id, ARRAY[servico_id], inicio,
    jsonb_build_object(servico_id::text, jsonb_build_object('precoCentavos', 4500, 'duracaoMinutos', 45))) AS id
FROM pedido_teste;
SELECT ok((SELECT id IS NOT NULL FROM resultado), 'A oferta revisada é registrada');

RESET ROLE;
SELECT is((SELECT preco_cobrado FROM agendamento_servico WHERE agendamento_id = (SELECT id FROM resultado)),
          45::numeric, 'A reserva guarda o novo preço');
SELECT is((SELECT data_hora_fim - data_hora FROM agendamento WHERE id = (SELECT id FROM resultado)),
          interval '45 minutes', 'A reserva usa a nova duração');

UPDATE servico SET preco = 50 WHERE id = (SELECT servico_id FROM pedido_teste);
SET LOCAL ROLE authenticated;
SELECT is((SELECT agendar_com_oferta(tentativa_id, barbearia_id, profissional_id, ARRAY[servico_id], inicio,
              jsonb_build_object(servico_id::text, jsonb_build_object('precoCentavos', 4500, 'duracaoMinutos', 45)))
            FROM pedido_teste), (SELECT id FROM resultado),
          'A oferta mudar de novo não invalida uma reserva já gravada com a mesma chave');
RESET ROLE;

SELECT * FROM finish();
ROLLBACK;
