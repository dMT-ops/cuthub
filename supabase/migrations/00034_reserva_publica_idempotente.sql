BEGIN;

CREATE SCHEMA IF NOT EXISTS reserva_privada;
REVOKE ALL ON SCHEMA reserva_privada FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA reserva_privada TO authenticated;

CREATE TABLE reserva_privada.tentativa (
  usuario_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tentativa_id uuid NOT NULL,
  agendamento_id uuid REFERENCES public.agendamento(id) ON DELETE SET NULL,
  PRIMARY KEY (usuario_id, tentativa_id)
);

CREATE INDEX ON reserva_privada.tentativa (agendamento_id);
ALTER TABLE reserva_privada.tentativa ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON reserva_privada.tentativa FROM PUBLIC, anon, authenticated;
GRANT SELECT ON reserva_privada.tentativa TO authenticated;
CREATE POLICY tentativa_leitura_do_dono ON reserva_privada.tentativa
  FOR SELECT TO authenticated USING (usuario_id = (SELECT auth.uid()));

CREATE FUNCTION reserva_privada.agendar(
  p_tentativa_id uuid, p_barbearia_id uuid, p_profissional_id uuid,
  p_servico_ids uuid[], p_data_hora timestamptz, p_observacoes text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_id uuid := auth.uid();
  v_agendamento_id uuid;
BEGIN
  IF v_usuario_id IS NULL OR p_tentativa_id IS NULL THEN
    RAISE EXCEPTION 'Autenticacao e tentativa obrigatorias' USING ERRCODE = '42501';
  END IF;

  -- Serializa reenvios da mesma tentativa, inclusive se o primeiro envio
  -- ainda estiver em andamento quando a consulta de recuperação rodar.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_usuario_id::text || ':' || p_tentativa_id::text, 0));
  SELECT t.agendamento_id INTO v_agendamento_id
    FROM reserva_privada.tentativa t
   WHERE t.usuario_id = v_usuario_id AND t.tentativa_id = p_tentativa_id;

  IF FOUND THEN
    IF v_agendamento_id IS NULL THEN
      RAISE EXCEPTION 'Agendamento desta tentativa foi removido';
    END IF;
    RETURN v_agendamento_id;
  END IF;

  v_agendamento_id := public.agendar_como_cliente(
    p_barbearia_id, p_profissional_id, p_servico_ids, p_data_hora, p_observacoes
  );
  INSERT INTO reserva_privada.tentativa (usuario_id, tentativa_id, agendamento_id)
  VALUES (v_usuario_id, p_tentativa_id, v_agendamento_id);
  RETURN v_agendamento_id;
END;
$$;

CREATE FUNCTION public.agendar_com_tentativa(
  p_tentativa_id uuid, p_barbearia_id uuid, p_profissional_id uuid,
  p_servico_ids uuid[], p_data_hora timestamptz, p_observacoes text DEFAULT NULL
)
RETURNS uuid
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT reserva_privada.agendar(
    p_tentativa_id, p_barbearia_id, p_profissional_id, p_servico_ids, p_data_hora, p_observacoes
  );
$$;

CREATE FUNCTION public.consultar_tentativa_de_reserva(p_tentativa_id uuid)
RETURNS uuid
LANGUAGE sql STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT t.agendamento_id
    FROM reserva_privada.tentativa t
   WHERE t.tentativa_id = p_tentativa_id AND t.usuario_id = (SELECT auth.uid());
$$;

REVOKE ALL ON FUNCTION reserva_privada.agendar(uuid, uuid, uuid, uuid[], timestamptz, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION reserva_privada.agendar(uuid, uuid, uuid, uuid[], timestamptz, text) TO authenticated;
REVOKE ALL ON FUNCTION public.agendar_com_tentativa(uuid, uuid, uuid, uuid[], timestamptz, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.agendar_com_tentativa(uuid, uuid, uuid, uuid[], timestamptz, text) TO authenticated;
REVOKE ALL ON FUNCTION public.consultar_tentativa_de_reserva(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consultar_tentativa_de_reserva(uuid) TO authenticated;

COMMIT;
