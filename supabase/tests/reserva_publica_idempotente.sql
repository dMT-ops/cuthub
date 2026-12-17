-- Executar no Supabase local com o seed de desenvolvimento.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(7);

CREATE TEMP TABLE pedido_teste AS
SELECT jsonb_build_object(s.id::text, jsonb_build_object('precoCentavos', (s.preco * 100)::bigint,
       'duracaoMinutos', s.duracao_minutos)) AS oferta,
       gen_random_uuid() AS tentativa_id, gen_random_uuid() AS profissional_id,
       c.barbearia_id, c.usuario_id, s.id AS servico_id,
       -- O feriado geral da 00008 termina 11 dias após o seed.
       ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 14 + time '10:00')
         AT TIME ZONE 'America/Sao_Paulo' AS inicio
  FROM cliente c JOIN auth.users u ON u.id = c.usuario_id
  JOIN servico s ON s.barbearia_id = c.barbearia_id AND s.status = 'ativo'
 WHERE u.email = 'cliente@cuthub.com'
   AND c.barbearia_id = 'b1b1b1b1-e5f6-7a8b-9c0d-1e2f3a4b5c6d'
 ORDER BY s.duracao_minutos, s.id LIMIT 1;

INSERT INTO profissional (id, barbearia_id, nome)
SELECT profissional_id, barbearia_id, 'Profissional de teste' FROM pedido_teste;

INSERT INTO horario_trabalho (barbearia_id, profissional_id, dia_semana, hora_inicio, hora_fim)
SELECT barbearia_id, profissional_id,
       extract(dow FROM inicio AT TIME ZONE 'America/Sao_Paulo')::int,
       '09:00', '18:00'
  FROM pedido_teste;

GRANT SELECT ON pedido_teste TO authenticated;
DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', (SELECT usuario_id::text FROM pedido_teste), true);
END;
$$;
SET LOCAL ROLE authenticated;

SELECT is((SELECT consultar_tentativa_de_reserva(tentativa_id) FROM pedido_teste),
          NULL::uuid, 'Tentativa nova não tem reserva');

CREATE TEMP TABLE resultado AS
SELECT agendar_com_oferta(tentativa_id, barbearia_id, profissional_id, ARRAY[servico_id], inicio, oferta) AS id
  FROM pedido_teste;
SELECT ok((SELECT id IS NOT NULL FROM resultado), 'A confirmação grava a reserva');
SELECT is((SELECT consultar_tentativa_de_reserva(tentativa_id) FROM pedido_teste),
          (SELECT id FROM resultado), 'O titular recupera a reserva');
SELECT is((SELECT agendar_com_oferta(tentativa_id, barbearia_id, profissional_id,
                                       ARRAY[servico_id], inicio + interval '1 hour', oferta) FROM pedido_teste),
          (SELECT id FROM resultado), 'Reenvio com a mesma chave devolve a reserva original');

RESET ROLE;
SELECT is((SELECT count(*) FROM agendamento WHERE profissional_id = (SELECT profissional_id FROM pedido_teste)),
          1::bigint, 'A tentativa grava apenas uma reserva');

DO $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub',
    (SELECT id::text FROM auth.users WHERE email = 'ownera@cuthub.com'), true);
END;
$$;
SET LOCAL ROLE authenticated;
SELECT is((SELECT consultar_tentativa_de_reserva(tentativa_id) FROM pedido_teste),
          NULL::uuid, 'Outra conta não consegue ler o resultado');
RESET ROLE;
SELECT ok(NOT has_function_privilege('anon', 'public.consultar_tentativa_de_reserva(uuid)', 'EXECUTE'),
          'Sessão anônima não pode consultar tentativas');

SELECT * FROM finish();
ROLLBACK;
