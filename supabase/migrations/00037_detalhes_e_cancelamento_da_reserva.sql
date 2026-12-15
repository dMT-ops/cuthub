BEGIN;

CREATE OR REPLACE VIEW public.meus_agendamentos AS  SELECT a.id,
    a.barbearia_id,
    b.nome AS barbearia_nome,
    b.slug AS barbearia_slug,
    a.data_hora,
    a.data_hora_fim,
    a.status,
    a.profissional_id,
    p.nome AS profissional_nome,
    a.criado_em,
    b.fuso_horario,
    COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object('nome', s.nome, 'preco_cobrado', item.preco_cobrado)
        ORDER BY s.nome, item.servico_id
      )
      FROM public.agendamento_servico item
      LEFT JOIN public.servico s ON s.id = item.servico_id AND s.barbearia_id = a.barbearia_id
      WHERE item.agendamento_id = a.id
    ), '[]'::jsonb) AS servicos_registrados
   FROM ((agendamento a
     JOIN barbearia b ON ((b.id = a.barbearia_id)))
     LEFT JOIN profissional p ON ((p.id = a.profissional_id)))
  WHERE (EXISTS ( SELECT 1
           FROM cliente c
          WHERE ((c.id = a.cliente_id) AND (c.usuario_id = auth.uid()))));

-- Uma ação restrita ao titular da reserva, sem conceder UPDATE da tabela ao cliente.
CREATE FUNCTION reserva_privada.cancelar_agendamento_do_cliente(
  p_agendamento_id uuid, p_inicio_esperado timestamptz
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario uuid := auth.uid();
  v_reserva public.agendamento%ROWTYPE;
BEGIN
  IF v_usuario IS NULL OR public.conta_suspensa() THEN
    RAISE SQLSTATE '42501' USING MESSAGE = 'Conta sem acesso ao cancelamento';
  END IF;

  SELECT a.* INTO v_reserva
    FROM public.agendamento a
    JOIN public.cliente c ON c.id = a.cliente_id AND c.barbearia_id = a.barbearia_id
   WHERE a.id = p_agendamento_id AND c.usuario_id = v_usuario
     FOR UPDATE OF a FOR SHARE OF c;

  IF NOT FOUND THEN
    RAISE SQLSTATE 'PT404' USING MESSAGE = 'Agendamento não encontrado';
  END IF;

  IF v_reserva.data_hora IS DISTINCT FROM p_inicio_esperado THEN
    RAISE SQLSTATE 'PT409' USING MESSAGE = 'O horário mudou. Confira a reserva atualizada.';
  END IF;

  -- Uma resposta perdida pode ser recuperada repetindo a mesma ação.
  IF v_reserva.status = 'cancelado' THEN
    RETURN;
  END IF;

  IF v_reserva.status NOT IN ('pendente', 'confirmado')
      OR v_reserva.data_hora <= clock_timestamp() THEN
    RAISE SQLSTATE 'PT409' USING MESSAGE = 'Este agendamento não pode mais ser cancelado.';
  END IF;

  UPDATE public.agendamento
     SET status = 'cancelado', cancelado_por = 'cliente'
   WHERE id = v_reserva.id;
END;
$$;

CREATE FUNCTION public.cancelar_agendamento_do_cliente(
  p_agendamento_id uuid, p_inicio_esperado timestamptz
)
RETURNS void
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT reserva_privada.cancelar_agendamento_do_cliente(p_agendamento_id, p_inicio_esperado);
$$;

REVOKE ALL ON FUNCTION reserva_privada.cancelar_agendamento_do_cliente(uuid, timestamptz) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cancelar_agendamento_do_cliente(uuid, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION reserva_privada.cancelar_agendamento_do_cliente(uuid, timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancelar_agendamento_do_cliente(uuid, timestamptz) TO authenticated;

-- Solicitações pendentes recebem os avisos de solicitação e confirmação.
-- Lembretes de comparecimento são enviados apenas para horários confirmados.
CREATE OR REPLACE FUNCTION public.enviar_lembretes_de_agendamento()
 RETURNS TABLE(enviados_24h integer, enviados_2h integer)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_ag RECORD;
  v_24h INTEGER := 0;
  v_2h INTEGER := 0;
  v_quando TEXT;
  v_destinatario UUID;
BEGIN
  FOR v_ag IN
    SELECT a.id, a.data_hora, a.cliente_id, a.barbearia_id
      FROM agendamento a
      JOIN barbearia b ON b.id = a.barbearia_id
     WHERE a.lembrete_24h_em IS NULL
       AND a.status = 'confirmado'
       AND b.status = 'ativo'
       AND a.data_hora > now()
       AND a.data_hora <= now() + interval '24 hours'
     FOR UPDATE OF a SKIP LOCKED
  LOOP
    SELECT usuario_id INTO v_destinatario FROM cliente WHERE id = v_ag.cliente_id;

    IF v_ag.data_hora > now() + interval '3 hours' AND v_destinatario IS NOT NULL THEN
      SELECT to_char(v_ag.data_hora AT TIME ZONE COALESCE(b.fuso_horario, 'America/Sao_Paulo'),
                     'DD/MM "às" HH24:MI')
        INTO v_quando FROM barbearia b WHERE b.id = v_ag.barbearia_id;

      PERFORM criar_notificacao(
        v_destinatario,
        'Lembrete do seu atendimento',
        'Você tem horário marcado para ' || v_quando ||
        '. Se não puder ir, cancele para liberar a vaga.',
        'lembrete_24h',
        '/minha-conta/agendamentos',
        FALSE,
        v_ag.id   -- p_agendamento_id, novo em 00032
      );
      v_24h := v_24h + 1;
    END IF;

    UPDATE agendamento SET lembrete_24h_em = now() WHERE id = v_ag.id;
  END LOOP;

  FOR v_ag IN
    SELECT a.id, a.data_hora, a.cliente_id, a.barbearia_id
      FROM agendamento a
      JOIN barbearia b ON b.id = a.barbearia_id
     WHERE a.lembrete_2h_em IS NULL
       AND a.status = 'confirmado'
       AND b.status = 'ativo'
       AND a.data_hora > now()
       AND a.data_hora <= now() + interval '2 hours'
     FOR UPDATE OF a SKIP LOCKED
  LOOP
    SELECT usuario_id INTO v_destinatario FROM cliente WHERE id = v_ag.cliente_id;

    IF v_destinatario IS NOT NULL THEN
      SELECT to_char(v_ag.data_hora AT TIME ZONE COALESCE(b.fuso_horario, 'America/Sao_Paulo'),
                     'HH24:MI')
        INTO v_quando FROM barbearia b WHERE b.id = v_ag.barbearia_id;

      PERFORM criar_notificacao(
        v_destinatario,
        'Seu atendimento é às ' || v_quando,
        'Daqui a pouco. Chegue com alguns minutos de antecedência.',
        'lembrete_2h',
        '/minha-conta/agendamentos',
        FALSE,
        v_ag.id   -- p_agendamento_id, novo em 00032
      );
      v_2h := v_2h + 1;
    END IF;

    UPDATE agendamento SET lembrete_2h_em = now() WHERE id = v_ag.id;
  END LOOP;

  RETURN QUERY SELECT v_24h, v_2h;
END $function$;

COMMIT;
