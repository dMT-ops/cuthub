BEGIN;

-- Uma faixa aprovada gera vagas a cada 15 minutos a partir da abertura.
-- Limites absolutos no fuso da loja preservam o dia de término.
CREATE FUNCTION reserva_privada.vagas(
  p_loja uuid, p_profissional uuid, p_dia date, p_duracao interval, p_ignorar uuid DEFAULT NULL,
  p_gravacao boolean DEFAULT false
) RETURNS SETOF timestamptz
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $$
  SELECT DISTINCT vaga.inicio
    FROM public.barbearia b
    JOIN public.profissional p ON p.barbearia_id = b.id AND p.status = 'ativo'
    JOIN public.horario_trabalho h ON h.profissional_id = p.id AND h.barbearia_id = b.id
      AND h.ativo AND h.status_aprovacao = 'aprovado'
      AND h.dia_semana = extract(dow FROM p_dia)::int
   CROSS JOIN LATERAL generate_series(
     (p_dia + h.hora_inicio) AT TIME ZONE b.fuso_horario,
     ((p_dia + h.hora_fim) AT TIME ZONE b.fuso_horario) - p_duracao,
     interval '15 minutes'
   ) vaga(inicio)
   WHERE b.id = p_loja AND b.status = 'ativo' AND p.id = p_profissional
     AND p_duracao > interval '0' AND vaga.inicio > statement_timestamp()
     -- Na escrita, a exclusão agendamento_sem_sobreposicao decide inclusive
     -- disputas simultâneas e mantém o erro 23P01 reconhecido pelo cliente.
     AND (p_gravacao OR NOT EXISTS (
       SELECT 1 FROM public.agendamento a
        WHERE a.profissional_id = p.id AND a.id IS DISTINCT FROM p_ignorar
          AND a.status NOT IN ('cancelado', 'faltou')
          AND a.data_hora < vaga.inicio + p_duracao AND a.data_hora_fim > vaga.inicio
     ))
     AND NOT EXISTS (
       SELECT 1 FROM public.bloqueio bl
        WHERE bl.barbearia_id = b.id AND bl.status_aprovacao = 'aprovado'
          AND (bl.profissional_id = p.id OR bl.profissional_id IS NULL)
          AND bl.data_hora_inicio < vaga.inicio + p_duracao AND bl.data_hora_fim > vaga.inicio
     );
$$;
REVOKE ALL ON FUNCTION reserva_privada.vagas(uuid, uuid, date, interval, uuid, boolean) FROM PUBLIC, anon, authenticated;

-- A consulta pública só revela inícios livres. A gravação recalcula a duração pelos serviços.
CREATE FUNCTION public.horarios_para_reservar(p_profissional_id uuid, p_dia date, p_minutos integer)
RETURNS timestamptz[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT ARRAY(
    SELECT v.inicio FROM public.profissional p
    JOIN public.barbearia b ON b.id = p.barbearia_id AND b.listada_no_catalogo
    CROSS JOIN LATERAL reserva_privada.vagas(b.id, p.id, p_dia,
      make_interval(mins => CASE WHEN p_minutos BETWEEN 1 AND 1440 THEN p_minutos END)) v(inicio)
    WHERE p.id = p_profissional_id ORDER BY v.inicio
  );
$$;
REVOKE ALL ON FUNCTION public.horarios_para_reservar(uuid, date, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.horarios_para_reservar(uuid, date, integer) TO anon, authenticated;

CREATE OR REPLACE FUNCTION reserva_privada.horarios_para_remarcar(p_agendamento_id uuid, p_dia date)
RETURNS timestamptz[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT ARRAY(
    SELECT v.inicio FROM public.agendamento a
    JOIN public.cliente c ON c.id = a.cliente_id AND c.barbearia_id = a.barbearia_id
    CROSS JOIN LATERAL reserva_privada.vagas(a.barbearia_id, a.profissional_id, p_dia,
      a.data_hora_fim - a.data_hora, a.id) v(inicio)
    WHERE a.id = p_agendamento_id AND c.usuario_id = auth.uid() AND NOT public.conta_suspensa()
      AND a.status IN ('pendente', 'confirmado') AND a.data_hora > statement_timestamp()
      AND v.inicio <> a.data_hora ORDER BY v.inicio
  );
$$;

CREATE OR REPLACE FUNCTION public.agendar_como_cliente(p_barbearia_id uuid, p_profissional_id uuid, p_servico_ids uuid[], p_data_hora timestamp with time zone, p_observacoes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path = ''
AS $function$
DECLARE
  v_cliente_id UUID;
  v_agendamento_id UUID;
  v_duracao INTEGER;
  v_qtd INTEGER;
  v_fim TIMESTAMPTZ;
  v_nome TEXT;
  v_fuso TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Autenticacao obrigatoria';
  END IF;

  -- F7.4: conta suspensa nao agenda, nem chamando a API direto.
  IF public.conta_suspensa() THEN
    RAISE EXCEPTION 'Conta suspensa: entre em contato com o suporte do CutHub';
  END IF;

  IF p_servico_ids IS NULL OR array_length(p_servico_ids, 1) IS NULL THEN
    RAISE EXCEPTION 'Selecione ao menos um servico';
  END IF;

  IF p_data_hora <= statement_timestamp() THEN
    RAISE EXCEPTION 'Escolha um horario no futuro';
  END IF;

  -- A barbearia precisa estar no catálogo. Sem isto, uma barbearia que optou por
  -- sair continuaria recebendo agendamento de quem guardou o link.
  SELECT fuso_horario INTO v_fuso
  FROM public.barbearia
  WHERE id = p_barbearia_id AND listada_no_catalogo = true AND status = 'ativo';

  IF v_fuso IS NULL THEN
    RAISE EXCEPTION 'Esta barbearia nao esta aceitando agendamentos pelo site';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profissional
    WHERE id = p_profissional_id AND barbearia_id = p_barbearia_id AND status = 'ativo'
  ) THEN
    RAISE EXCEPTION 'Profissional indisponivel nesta barbearia';
  END IF;

  -- Todos os serviços precisam ser desta barbearia e estar ativos. Sem esta
  -- checagem, daria para montar um agendamento com o preco de outra barbearia.
  SELECT count(*), COALESCE(sum(duracao_minutos), 0)
  INTO v_qtd, v_duracao
  FROM public.servico
  WHERE id = ANY(p_servico_ids)
    AND barbearia_id = p_barbearia_id
    AND status = 'ativo';

  IF v_qtd <> array_length(p_servico_ids, 1) THEN
    RAISE EXCEPTION 'Algum servico selecionado nao esta disponivel';
  END IF;

  v_fim := p_data_hora + make_interval(mins => v_duracao);

  IF NOT EXISTS (
    SELECT 1 FROM reserva_privada.vagas(p_barbearia_id, p_profissional_id,
      (p_data_hora AT TIME ZONE v_fuso)::date, make_interval(mins => v_duracao), p_gravacao => true) v(inicio)
    WHERE v.inicio = p_data_hora
  ) THEN
    RAISE EXCEPTION 'Horario indisponivel nesta barbearia' USING ERRCODE = 'PT409';
  END IF;

  -- O cliente pode nunca ter sido atendido aqui. Neste caso o cadastro dele
  -- nasce agora, vinculado a conta — e nao duplica se ele voltar.
  SELECT id INTO v_cliente_id
  FROM public.cliente
  WHERE barbearia_id = p_barbearia_id AND usuario_id = auth.uid()
  LIMIT 1;

  IF v_cliente_id IS NULL THEN
    SELECT nome INTO v_nome FROM public.usuario_perfil WHERE id = auth.uid();

    INSERT INTO public.cliente (barbearia_id, usuario_id, nome, status)
    VALUES (p_barbearia_id, auth.uid(), COALESCE(NULLIF(btrim(v_nome), ''), 'Cliente'), 'ativo')
    RETURNING id INTO v_cliente_id;
  END IF;

  INSERT INTO public.agendamento (
    barbearia_id, cliente_id, profissional_id, data_hora, data_hora_fim, status, observacoes
  )
  VALUES (
    p_barbearia_id, v_cliente_id, p_profissional_id, p_data_hora, v_fim, 'pendente',
    NULLIF(btrim(COALESCE(p_observacoes, '')), '')
  )
  RETURNING id INTO v_agendamento_id;

  -- `preco_cobrado` congela o preço do momento, como o painel já faz: mudar a
  -- tabela depois não pode reescrever o que foi combinado.
  INSERT INTO public.agendamento_servico (agendamento_id, servico_id, preco_cobrado)
  SELECT v_agendamento_id, s.id, s.preco
  FROM public.servico s
  WHERE s.id = ANY(p_servico_ids) AND s.barbearia_id = p_barbearia_id;

  RETURN v_agendamento_id;
END;
$function$;

-- Só a confirmação com oferta aceita novas reservas pela API pública.
-- O encadeamento interno da 00035 continua sob o proprietário das funções.
REVOKE EXECUTE ON FUNCTION public.agendar_como_cliente(uuid, uuid, uuid[], timestamptz, text),
  public.agendar_com_tentativa(uuid, uuid, uuid, uuid[], timestamptz, text),
  reserva_privada.agendar(uuid, uuid, uuid, uuid[], timestamptz, text)
  FROM PUBLIC, anon, authenticated;

-- O balcão grava diretamente com o papel authenticated. Revalidar mesmo se
-- a escala mudou após abrir o formulário. As RPCs definer já validam a vaga.
CREATE FUNCTION reserva_privada.validar_vaga_balcao() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF NEW.data_hora_fim <= NEW.data_hora OR NOT EXISTS (
    SELECT 1 FROM public.barbearia b
    CROSS JOIN LATERAL reserva_privada.vagas(b.id, NEW.profissional_id,
      (NEW.data_hora AT TIME ZONE b.fuso_horario)::date,
      NEW.data_hora_fim - NEW.data_hora, p_gravacao => true) v(inicio)
    WHERE b.id = NEW.barbearia_id AND v.inicio = NEW.data_hora
  ) THEN
    RAISE EXCEPTION 'Horário indisponível. Consulte a agenda e escolha outra vaga.' USING ERRCODE = 'PT409';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION reserva_privada.validar_vaga_balcao() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER validar_vaga_balcao
BEFORE INSERT OR UPDATE OF data_hora, data_hora_fim, profissional_id, barbearia_id ON public.agendamento
FOR EACH ROW WHEN (current_user = 'authenticated')
EXECUTE FUNCTION reserva_privada.validar_vaga_balcao();


-- A agenda pode operar com a loja fora do catálogo. O acesso à grade interna
-- segue a leitura de agendamentos da 00023, inclusive ao mover a própria vaga.
CREATE FUNCTION public.horarios_do_balcao(
  p_barbearia_id uuid, p_profissional_id uuid, p_dia date, p_minutos integer,
  p_agendamento_id uuid DEFAULT NULL
) RETURNS TABLE (sem_jornada boolean, horarios timestamptz[])
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_duracao interval;
BEGIN
  IF public.conta_suspensa() OR (
    public.is_admin_supremo() OR (
      p_barbearia_id = public.get_barbearia_do_usuario()
      AND (public.is_gestor() OR p_profissional_id = public.get_profissional_id_do_usuario())
    )
  ) IS NOT TRUE THEN
    RAISE EXCEPTION 'Agenda indisponivel' USING ERRCODE = '42501';
  END IF;

  IF p_agendamento_id IS NOT NULL THEN
    SELECT a.data_hora_fim - a.data_hora INTO v_duracao
    FROM public.agendamento a WHERE a.id = p_agendamento_id
      AND a.barbearia_id = p_barbearia_id AND a.profissional_id = p_profissional_id
      AND a.status = 'confirmado';
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Agendamento indisponivel' USING ERRCODE = 'PT409';
    END IF;
  ELSIF p_minutos BETWEEN 1 AND 1440 THEN
    v_duracao := make_interval(mins => p_minutos);
  END IF;

  RETURN QUERY SELECT NOT EXISTS (
    SELECT 1 FROM public.horario_trabalho h
    WHERE h.barbearia_id = p_barbearia_id AND h.profissional_id = p_profissional_id
      AND h.dia_semana = extract(dow FROM p_dia)::int AND h.ativo AND h.status_aprovacao = 'aprovado'
  ), ARRAY(
    SELECT v.inicio FROM reserva_privada.vagas(p_barbearia_id, p_profissional_id, p_dia,
      v_duracao, p_agendamento_id) v(inicio) ORDER BY v.inicio
  );
END;
$$;
REVOKE ALL ON FUNCTION public.horarios_do_balcao(uuid, uuid, date, integer, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.horarios_do_balcao(uuid, uuid, date, integer, uuid) TO authenticated;
COMMIT;
