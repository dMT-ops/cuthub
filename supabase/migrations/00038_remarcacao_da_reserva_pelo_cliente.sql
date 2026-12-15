BEGIN;

-- A grade e a confirmação compartilham a mesma regra de duração, escala e folgas.
CREATE FUNCTION reserva_privada.horarios_para_remarcar(p_agendamento_id uuid, p_dia date)
RETURNS timestamptz[]
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT COALESCE(array_agg(DISTINCT vaga.inicio ORDER BY vaga.inicio), ARRAY[]::timestamptz[])
    FROM public.agendamento a
    JOIN public.cliente c ON c.id = a.cliente_id AND c.barbearia_id = a.barbearia_id
    JOIN public.barbearia b ON b.id = a.barbearia_id AND b.status = 'ativo'
    JOIN public.profissional p ON p.id = a.profissional_id AND p.barbearia_id = b.id AND p.status = 'ativo'
    JOIN public.horario_trabalho h ON h.profissional_id = p.id AND h.barbearia_id = b.id
       AND h.ativo AND h.status_aprovacao = 'aprovado'
       AND h.dia_semana = EXTRACT(DOW FROM p_dia)::int
   CROSS JOIN LATERAL (SELECT a.data_hora_fim - a.data_hora AS valor) duracao
   CROSS JOIN LATERAL generate_series(
     (p_dia + h.hora_inicio) AT TIME ZONE b.fuso_horario,
     ((p_dia + h.hora_fim) AT TIME ZONE b.fuso_horario) - duracao.valor,
     interval '15 minutes'
   ) AS vaga(inicio)
   WHERE a.id = p_agendamento_id AND c.usuario_id = auth.uid()
     AND NOT public.conta_suspensa()
     AND a.status IN ('pendente', 'confirmado')
     AND a.data_hora > statement_timestamp() AND duracao.valor > interval '0'
     AND vaga.inicio > statement_timestamp() AND vaga.inicio <> a.data_hora
     AND NOT EXISTS (
       SELECT 1 FROM public.agendamento outro
        WHERE outro.profissional_id = p.id AND outro.id <> a.id
          AND outro.status NOT IN ('cancelado', 'faltou')
          AND outro.data_hora < vaga.inicio + duracao.valor
          AND outro.data_hora_fim > vaga.inicio
     )
     AND NOT EXISTS (
       SELECT 1 FROM public.bloqueio bloqueio
        WHERE bloqueio.barbearia_id = b.id
          AND (bloqueio.profissional_id = p.id OR bloqueio.profissional_id IS NULL)
          AND bloqueio.status_aprovacao = 'aprovado'
          AND bloqueio.data_hora_inicio < vaga.inicio + duracao.valor
          AND bloqueio.data_hora_fim > vaga.inicio
     );
$$;

CREATE FUNCTION reserva_privada.remarcar_agendamento_do_cliente(
  p_agendamento_id uuid, p_inicio_esperado timestamptz, p_novo_inicio timestamptz
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario uuid := auth.uid();
  v_reserva public.agendamento%ROWTYPE;
  v_fuso text;
BEGIN
  IF v_usuario IS NULL OR public.conta_suspensa() THEN
    RAISE SQLSTATE '42501' USING MESSAGE = 'Conta sem acesso à remarcação';
  END IF;

  SELECT a.* INTO v_reserva
    FROM public.agendamento a
    JOIN public.cliente c ON c.id = a.cliente_id AND c.barbearia_id = a.barbearia_id
   WHERE a.id = p_agendamento_id AND c.usuario_id = v_usuario
     FOR UPDATE OF a FOR SHARE OF c;

  IF NOT FOUND THEN
    RAISE SQLSTATE 'PT404' USING MESSAGE = 'Agendamento não encontrado';
  END IF;

  IF v_reserva.status NOT IN ('pendente', 'confirmado')
      OR v_reserva.data_hora <= clock_timestamp() THEN
    RAISE SQLSTATE 'PT422' USING MESSAGE = 'Este agendamento não pode mais ser remarcado.';
  END IF;

  -- Se a primeira resposta se perdeu, o mesmo destino já gravado é sucesso.
  IF v_reserva.data_hora = p_novo_inicio THEN
    RETURN;
  END IF;

  IF v_reserva.data_hora IS DISTINCT FROM p_inicio_esperado THEN
    RAISE SQLSTATE 'PT422' USING MESSAGE = 'O agendamento mudou. Confira o horário atualizado.';
  END IF;

  SELECT fuso_horario INTO v_fuso FROM public.barbearia WHERE id = v_reserva.barbearia_id;
  IF p_novo_inicio IS NULL OR NOT isfinite(p_novo_inicio)
      OR p_novo_inicio <= clock_timestamp()
      OR NOT (p_novo_inicio = ANY(reserva_privada.horarios_para_remarcar(
        v_reserva.id, (p_novo_inicio AT TIME ZONE v_fuso)::date
      ))) THEN
    RAISE SQLSTATE 'PT409' USING MESSAGE = 'Esse horário não está mais disponível. Seu horário original foi mantido.';
  END IF;

  -- O constraint de exclusão desempata uma reserva inserida após a consulta.
  UPDATE public.agendamento
     SET data_hora = p_novo_inicio,
         data_hora_fim = p_novo_inicio + (v_reserva.data_hora_fim - v_reserva.data_hora)
   WHERE id = v_reserva.id;
EXCEPTION WHEN exclusion_violation THEN
  RAISE SQLSTATE 'PT409' USING MESSAGE = 'Esse horário não está mais disponível. Seu horário original foi mantido.';
END;
$$;

CREATE FUNCTION public.horarios_para_remarcar(p_agendamento_id uuid, p_dia date)
RETURNS timestamptz[]
LANGUAGE sql
STABLE SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT reserva_privada.horarios_para_remarcar(p_agendamento_id, p_dia);
$$;

CREATE FUNCTION public.remarcar_agendamento_do_cliente(
  p_agendamento_id uuid, p_inicio_esperado timestamptz, p_novo_inicio timestamptz
)
RETURNS void
LANGUAGE sql
SECURITY INVOKER
SET search_path = ''
AS $$
  SELECT reserva_privada.remarcar_agendamento_do_cliente(p_agendamento_id, p_inicio_esperado, p_novo_inicio);
$$;

REVOKE ALL ON FUNCTION public.horarios_para_remarcar(uuid, date),
  reserva_privada.horarios_para_remarcar(uuid, date),
  public.remarcar_agendamento_do_cliente(uuid, timestamptz, timestamptz),
  reserva_privada.remarcar_agendamento_do_cliente(uuid, timestamptz, timestamptz) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.horarios_para_remarcar(uuid, date),
  reserva_privada.horarios_para_remarcar(uuid, date),
  public.remarcar_agendamento_do_cliente(uuid, timestamptz, timestamptz),
  reserva_privada.remarcar_agendamento_do_cliente(uuid, timestamptz, timestamptz) TO authenticated;

-- A remarcação preserva o status e avisa a contraparte também em solicitações pendentes.
CREATE OR REPLACE FUNCTION public.notificar_agendamento_remarcado()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usuario_barbeiro uuid;
  v_usuario_cliente uuid;
  v_nome_cliente text;
  v_nome_barbearia text;
  v_quando text;
BEGIN
  IF NEW.data_hora IS NOT DISTINCT FROM OLD.data_hora
     OR NEW.status IS DISTINCT FROM OLD.status
     OR NEW.status NOT IN ('pendente', 'confirmado') THEN
    RETURN NEW;
  END IF;

  DELETE FROM public.notificacao
   WHERE agendamento_id = NEW.id AND tipo = 'agendamento_remarcado';

  SELECT p.usuario_id INTO v_usuario_barbeiro
    FROM public.profissional p WHERE p.id = NEW.profissional_id;
  SELECT c.usuario_id, c.nome INTO v_usuario_cliente, v_nome_cliente
    FROM public.cliente c WHERE c.id = NEW.cliente_id;
  SELECT b.nome, to_char(NEW.data_hora AT TIME ZONE COALESCE(b.fuso_horario, 'America/Sao_Paulo'),
                         'DD/MM "às" HH24:MI')
    INTO v_nome_barbearia, v_quando
    FROM public.barbearia b WHERE b.id = NEW.barbearia_id;

  -- Se os papéis coincidem, a mensagem da reserva pessoal é a única necessária.
  IF v_usuario_barbeiro IS DISTINCT FROM v_usuario_cliente THEN
    PERFORM public.criar_notificacao(
      v_usuario_barbeiro, 'Horário remarcado',
      'O horário de ' || COALESCE(v_nome_cliente, 'um cliente') || ' foi remarcado para ' || v_quando ||
      CASE WHEN NEW.status = 'pendente' THEN '. O pedido ainda aguarda confirmação.' ELSE '.' END,
      'agendamento_remarcado', '/dashboard/agenda', FALSE, NEW.id
    );
  END IF;

  PERFORM public.criar_notificacao(
    v_usuario_cliente, 'Horário remarcado',
    'Seu horário em ' || COALESCE(v_nome_barbearia, 'a barbearia') || ' foi remarcado para ' || v_quando ||
      CASE WHEN NEW.status = 'pendente' THEN '. O pedido ainda aguarda confirmação.' ELSE '.' END,
    'agendamento_remarcado', '/minha-conta/agendamentos', FALSE, NEW.id
  );
  RETURN NEW;
END;
$$;

COMMIT;
