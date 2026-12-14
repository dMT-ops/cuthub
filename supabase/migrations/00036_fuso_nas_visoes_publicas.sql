-- Acrescenta o fuso da própria loja e preserva os filtros de visibilidade.
CREATE OR REPLACE VIEW public.barbearia_publica AS  SELECT b.id,
    b.slug,
    b.nome,
    b.cidade,
    b.estado,
    c.tema_descricao AS descricao,
    c.tema_logo_url AS logo_url,
    c.tema_banner_url AS banner_url,
    c.tema_cor_primaria AS cor_primaria,
    (((((c.tema_logo_url IS NOT NULL))::integer + ((c.tema_banner_url IS NOT NULL))::integer) + ((c.tema_descricao IS NOT NULL))::integer) + ((c.tema_cor_primaria IS NOT NULL))::integer) AS perfil_completude,
    b.fuso_horario
   FROM (barbearia b
     LEFT JOIN configuracao_barbearia c ON ((c.barbearia_id = b.id)))
  WHERE ((b.listada_no_catalogo = true) AND ((b.status)::text = 'ativo'::text));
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
    b.fuso_horario
   FROM ((agendamento a
     JOIN barbearia b ON ((b.id = a.barbearia_id)))
     LEFT JOIN profissional p ON ((p.id = a.profissional_id)))
  WHERE (EXISTS ( SELECT 1
           FROM cliente c
          WHERE ((c.id = a.cliente_id) AND (c.usuario_id = auth.uid()))));
CREATE OR REPLACE VIEW public.promocao_publica AS  SELECT p.id,
    p.barbearia_id,
    p.titulo,
    p.descricao,
    p.desconto_percentual,
    p.regras,
    p.data_inicio,
    p.data_fim,
    b.fuso_horario
   FROM (promocao p
     JOIN barbearia b ON ((b.id = p.barbearia_id)))
  WHERE ((p.status = 'ativo'::status_registro) AND (p.data_inicio <= now()) AND (p.data_fim >= now()) AND (b.listada_no_catalogo = true) AND ((b.status)::text = 'ativo'::text));
