BEGIN;

-- Espera remarcações em andamento antes de consolidar os avisos que elas geraram.
LOCK TABLE public.agendamento IN SHARE ROW EXCLUSIVE MODE;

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
     OR NEW.status <> 'confirmado' OR OLD.status <> 'confirmado' THEN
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
      'O horário de ' || COALESCE(v_nome_cliente, 'um cliente') || ' foi remarcado para ' || v_quando || '.',
      'agendamento_remarcado', '/dashboard/agenda', FALSE, NEW.id
    );
  END IF;

  PERFORM public.criar_notificacao(
    v_usuario_cliente, 'Horário remarcado',
    'Seu horário em ' || COALESCE(v_nome_barbearia, 'a barbearia') || ' foi remarcado para ' || v_quando || '.',
    'agendamento_remarcado', '/minha-conta/agendamentos', FALSE, NEW.id
  );
  RETURN NEW;
END;
$$;

-- Mantém a cópia pessoal já existente, inclusive seu estado de leitura.
DELETE FROM public.notificacao AS profissional
 USING public.notificacao AS cliente
 WHERE profissional.tipo = 'agendamento_remarcado'
   AND cliente.tipo = profissional.tipo
   AND cliente.usuario_id = profissional.usuario_id
   AND cliente.agendamento_id = profissional.agendamento_id
   AND cliente.link_acao = '/minha-conta/agendamentos'
   AND profissional.link_acao = '/dashboard/agenda';

COMMIT;
