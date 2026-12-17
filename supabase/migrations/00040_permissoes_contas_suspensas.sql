BEGIN;

-- A suspensão é consultada no banco em cada instrução, inclusive com JWT anterior.
-- Os helpers são usados também pelas políticas dos arquivos no Storage.
CREATE OR REPLACE FUNCTION public.get_barbearia_do_usuario() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT barbearia_id FROM public.usuario_perfil WHERE id = auth.uid() AND status = 'ativo';
$$;

CREATE OR REPLACE FUNCTION public.get_profissional_id_do_usuario() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT p.id FROM public.profissional p
  JOIN public.usuario_perfil u ON u.id = p.usuario_id AND u.barbearia_id = p.barbearia_id
  WHERE u.id = auth.uid() AND u.status = 'ativo' AND p.status = 'ativo'
  ORDER BY p.id LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_admin_supremo() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.usuario_perfil
    WHERE id = auth.uid() AND status = 'ativo' AND tipo = 'admin_supremo');
$$;

CREATE OR REPLACE FUNCTION public.is_owner() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.usuario_perfil
    WHERE id = auth.uid() AND status = 'ativo' AND tipo = 'owner' AND barbearia_id IS NOT NULL);
$$;

CREATE OR REPLACE FUNCTION public.is_gestor() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.usuario_perfil
    WHERE id = auth.uid() AND status = 'ativo' AND tipo IN ('owner', 'gerente')
      AND barbearia_id IS NOT NULL);
$$;

-- As duas RPCs de cadastro da equipe e dos clientes exigem gestão da loja.
CREATE OR REPLACE FUNCTION public.checar_acesso_barbearia(p_barbearia_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Autenticacao obrigatoria' USING ERRCODE = '42501';
  END IF;
  IF public.conta_suspensa() THEN
    RAISE EXCEPTION 'Conta suspensa: entre em contato com o suporte do CutHub' USING ERRCODE = '42501';
  END IF;
  IF p_barbearia_id IS NULL OR (NOT public.is_admin_supremo() AND
    (NOT public.is_gestor() OR p_barbearia_id IS DISTINCT FROM public.get_barbearia_do_usuario())) THEN
    RAISE EXCEPTION 'Operacao nao permitida para esta barbearia' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- Adicionar, alterar e remover gestores requer proprietário ou administração.
CREATE OR REPLACE FUNCTION public.checar_gestao_de_acesso(p_barbearia_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM public.checar_acesso_barbearia(p_barbearia_id);
  IF NOT (public.is_admin_supremo() OR public.is_owner()) THEN
    RAISE EXCEPTION 'Apenas o proprietario pode gerenciar acessos' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- O perfil nasce pelo gatilho do Auth. Mudança de papel, vínculo ou status
-- passa pelas funções de gestão e administração, que preservam a auditoria.
REVOKE INSERT, UPDATE, DELETE ON public.usuario_perfil FROM PUBLIC, anon, authenticated;
GRANT UPDATE (nome) ON public.usuario_perfil TO authenticated;
CREATE POLICY perfil_suspenso_leitura ON public.usuario_perfil AS RESTRICTIVE
  FOR SELECT TO authenticated USING (id = (SELECT auth.uid()) OR NOT (SELECT public.conta_suspensa()));
CREATE POLICY perfil_ativo_edicao ON public.usuario_perfil AS RESTRICTIVE
  FOR UPDATE TO authenticated USING (NOT (SELECT public.conta_suspensa()))
  WITH CHECK (NOT (SELECT public.conta_suspensa()));

-- O predicado restritivo também se aplica às políticas pessoais (favoritos,
-- histórico, sino) que independem de vínculo com uma barbearia.
DO $$
DECLARE
  tabela text;
BEGIN
  FOREACH tabela IN ARRAY ARRAY[
    'agendamento','agendamento_servico','auditoria_plataforma','barbearia',
    'bloqueio','cliente','configuracao_barbearia','despesa_recorrente','favorito',
    'horario_trabalho','lancamento_financeiro','notificacao','produto',
    'profissional','promocao','servico','solicitacao_jornada'
  ] LOOP
    EXECUTE format('CREATE POLICY exige_conta_ativa ON public.%I AS RESTRICTIVE
      FOR ALL TO authenticated USING (NOT (SELECT public.conta_suspensa()))
      WITH CHECK (NOT (SELECT public.conta_suspensa()))', tabela);
    EXECUTE format('REVOKE TRUNCATE, REFERENCES, TRIGGER ON public.%I FROM PUBLIC, anon, authenticated', tabela);
  END LOOP;
END;
$$;
REVOKE TRUNCATE, REFERENCES, TRIGGER ON public.usuario_perfil FROM PUBLIC, anon, authenticated;
CREATE POLICY tentativa_conta_ativa ON reserva_privada.tentativa AS RESTRICTIVE
  FOR SELECT TO authenticated USING (NOT (SELECT public.conta_suspensa()));

-- Funções de uso interno são invocadas pelos gatilhos e RPCs definidoras.
REVOKE EXECUTE ON FUNCTION public.criar_notificacao(uuid,text,text,text,text,boolean,uuid),
  public.perfil_por_email(text), public.checar_acesso_barbearia(uuid),
  public.checar_gestao_de_acesso(uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.adicionar_gestor(text,text,public.tipo_usuario,uuid),
  public.alterar_papel_gestor(uuid,public.tipo_usuario), public.remover_gestor(uuid)
  FROM PUBLIC, anon;

-- A visão executa com as permissões do proprietário. Exige a conta ativa
-- e a correspondência entre ficha e loja, além da titularidade.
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
  WHERE NOT (SELECT public.conta_suspensa()) AND (EXISTS ( SELECT 1
           FROM cliente c
          WHERE c.barbearia_id = a.barbearia_id AND ((c.id = a.cliente_id) AND (c.usuario_id = auth.uid()))));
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

  -- Suspensão também interrompe a recuperação de uma tentativa anterior.
  IF public.conta_suspensa() THEN
    RAISE EXCEPTION 'Conta suspensa: entre em contato com o suporte do CutHub' USING ERRCODE = '42501';
  END IF;
  -- Mesmo bloqueio da 00034: uma confirmação já gravada continua válida
  -- mesmo se o catálogo mudou enquanto o cliente recuperava a resposta.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_usuario_id::text || ':' || p_tentativa_id::text, 0));
  IF NOT EXISTS (
    SELECT 1 FROM reserva_privada.tentativa
     WHERE usuario_id = v_usuario_id AND tentativa_id = p_tentativa_id
  ) THEN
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

-- Alteração e remoção operam apenas sobre gestores da loja autorizada.
-- Trava o vínculo até o fim da operação para não usar uma loja desatualizada.
CREATE FUNCTION reserva_privada.validar_gestor_alvo(p_usuario_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  v_loja uuid;
  v_fundador uuid;
BEGIN
  SELECT u.barbearia_id, b.criado_por INTO v_loja, v_fundador
    FROM public.usuario_perfil u JOIN public.barbearia b ON b.id = u.barbearia_id
   WHERE u.id = p_usuario_id AND u.tipo IN ('owner','gerente')
     AND (public.is_admin_supremo() OR u.barbearia_id = public.get_barbearia_do_usuario())
   FOR UPDATE OF u;
  PERFORM public.checar_gestao_de_acesso(v_loja);
  IF p_usuario_id = auth.uid() OR p_usuario_id = v_fundador THEN
    RAISE EXCEPTION 'Não é possível alterar ou remover o próprio acesso ou o do fundador.' USING ERRCODE = '42501';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION reserva_privada.validar_gestor_alvo(uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.alterar_papel_gestor(p_usuario_id uuid, p_novo_tipo public.tipo_usuario)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM reserva_privada.validar_gestor_alvo(p_usuario_id);
  IF p_novo_tipo IS NULL OR p_novo_tipo NOT IN ('owner', 'gerente') THEN
    RAISE EXCEPTION 'Papel invalido: use owner ou gerente';
  END IF;
  PERFORM set_config('app.vinculo_autorizado', 'on', true);
  UPDATE public.usuario_perfil SET tipo = p_novo_tipo WHERE id = p_usuario_id;
  PERFORM set_config('app.vinculo_autorizado', '', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.remover_gestor(p_usuario_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM reserva_privada.validar_gestor_alvo(p_usuario_id);
  PERFORM set_config('app.vinculo_autorizado', 'on', true);
  UPDATE public.usuario_perfil SET barbearia_id = NULL, tipo = 'cliente' WHERE id = p_usuario_id;
  PERFORM set_config('app.vinculo_autorizado', '', true);
END;
$$;
COMMIT;
