BEGIN;

CREATE OR REPLACE FUNCTION reserva_privada.agendar_com_oferta(
  p_tentativa_id uuid, p_barbearia_id uuid, p_profissional_id uuid,
  p_servico_ids uuid[], p_data_hora timestamptz, p_oferta jsonb, p_observacoes text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid := auth.uid();
  v_quantidade bigint;
  v_oferta jsonb;
BEGIN
  IF v_usuario_id IS NULL OR p_tentativa_id IS NULL THEN
    RAISE EXCEPTION 'Autenticacao e tentativa obrigatorias' USING ERRCODE = '42501';
  END IF;

  -- Mesmo bloqueio da 00034: uma confirmação já gravada continua válida
  -- mesmo se o catálogo mudou enquanto o cliente recuperava a resposta.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_usuario_id::text || ':' || p_tentativa_id::text, 0));
  IF NOT EXISTS (
    SELECT 1 FROM reserva_privada.tentativa
     WHERE usuario_id = v_usuario_id AND tentativa_id = p_tentativa_id
  ) THEN
    IF public.conta_suspensa() THEN
      RAISE EXCEPTION 'Conta suspensa: entre em contato com o suporte do CutHub';
    END IF;
    PERFORM 1 FROM public.barbearia
     WHERE id = p_barbearia_id AND listada_no_catalogo AND status = 'ativo'
     FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Esta barbearia nao esta aceitando agendamentos pelo site';
    END IF;

    -- Impede uma edição concorrente do preço ou duração até o fim da gravação.
    SELECT count(*), jsonb_object_agg(s.id::text,
      jsonb_build_object('precoCentavos', (s.preco * 100)::bigint, 'duracaoMinutos', s.duracao_minutos))
      INTO v_quantidade, v_oferta
      FROM (
        SELECT id, preco, duracao_minutos
          FROM public.servico
         WHERE id = ANY(p_servico_ids) AND barbearia_id = p_barbearia_id AND status = 'ativo'
         ORDER BY id
         FOR SHARE
      ) s;

    IF v_quantidade = 0 OR v_quantidade <> cardinality(p_servico_ids) THEN
      RAISE EXCEPTION 'Algum servico selecionado nao esta disponivel';
    END IF;

    IF p_oferta IS DISTINCT FROM v_oferta THEN
      RAISE EXCEPTION USING ERRCODE = 'PT409', MESSAGE = 'Oferta da reserva mudou', DETAIL = v_oferta::text;
    END IF;
  END IF;

  RETURN reserva_privada.agendar(
    p_tentativa_id, p_barbearia_id, p_profissional_id, p_servico_ids, p_data_hora, p_observacoes
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.agendar_com_oferta(
  p_tentativa_id uuid, p_barbearia_id uuid, p_profissional_id uuid,
  p_servico_ids uuid[], p_data_hora timestamptz, p_oferta jsonb, p_observacoes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT reserva_privada.agendar_com_oferta(
    p_tentativa_id, p_barbearia_id, p_profissional_id, p_servico_ids, p_data_hora, p_oferta, p_observacoes
  );
$$;

REVOKE ALL ON FUNCTION reserva_privada.agendar_com_oferta(uuid, uuid, uuid, uuid[], timestamptz, jsonb, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION reserva_privada.agendar_com_oferta(uuid, uuid, uuid, uuid[], timestamptz, jsonb, text) TO authenticated;
REVOKE ALL ON FUNCTION public.agendar_com_oferta(uuid, uuid, uuid, uuid[], timestamptz, jsonb, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.agendar_com_oferta(uuid, uuid, uuid, uuid[], timestamptz, jsonb, text) TO authenticated;

COMMIT;
