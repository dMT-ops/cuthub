import { useMutation, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { z } from 'zod';
import { TZDate } from '@date-fns/tz';
import { Link, useNavigate } from 'react-router-dom';
import { format } from 'date-fns';
import { ptBR } from 'date-fns/locale';
import { CalendarDays, RotateCcw } from 'lucide-react';

import { Button } from '@/components/ui/button';
import {
  AlertDialog, AlertDialogCancel, AlertDialogContent, AlertDialogDescription,
  AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger,
} from '@/components/ui/alert-dialog';
import { formatarMoeda } from '@/lib/utils';
import { supabase } from '@/lib/supabase';
import { Badge } from '@/components/ui/badge';
import { Skeleton } from '@/components/ui/skeleton';
import { EmptyState } from '@/components/shared/EmptyState';
import { useMeusAgendamentos } from '@/hooks/useMeusAgendamentos';
import { RemarcarReserva } from '@/components/cliente/RemarcarReserva';
import { BotaoFavorito } from '@/components/publico/BotaoFavorito';
import type { Database } from '@/types/database.types';

type MeuAgendamento = Database['public']['Views']['meus_agendamentos']['Row'];

const ROTULO_STATUS: Record<Database['public']['Enums']['status_agendamento'], string> = {
  pendente: 'Aguardando confirmação',
  confirmado: 'Confirmado',
  em_atendimento: 'Em atendimento',
  concluido: 'Concluído',
  cancelado: 'Cancelado',
  faltou: 'Não compareceu',
};
const servicosRegistrados = z.array(z.object({
  nome: z.string().nullable(),
  preco_cobrado: z.number(),
}));

function useAtualizarAgendas() {
  const queryClient = useQueryClient();
  return () => {
    for (const chave of [
      'meus_agendamentos', 'ocupacao_publica', 'agendamentos', 'disponibilidade',
      'agendamentos_proximos', 'dashboard_proximos', 'horarios_para_remarcar', 'notificacoes',
    ]) {
      void queryClient.invalidateQueries({ queryKey: [chave] });
    }
  };
}

function CancelarReserva({ id, inicio, horario, aoCancelar }: {
  id: string; inicio: string; horario: string; aoCancelar: () => void;
}) {
  const queryClient = useQueryClient();
  const { mutate, isPending, isSuccess, error, reset } = useMutation({
    mutationFn: async () => {
      const { error } = await supabase.rpc('cancelar_agendamento_do_cliente', {
        p_agendamento_id: id, p_inicio_esperado: inicio,
      });
      if (error) {
        if (error.code === 'PT404' || error.code === 'PT409') {
          void queryClient.invalidateQueries({ queryKey: ['meus_agendamentos'] });
          throw new Error(error.message);
        }
        throw new Error('Não foi possível confirmar o cancelamento. Você pode tentar de novo.');
      }
    },
    onSuccess: () => {
      toast.success('Agendamento cancelado. Ele continua no histórico.');
      aoCancelar();
    },
  });

  if (isSuccess) return <Badge variant="secondary">Cancelamento registrado</Badge>;

  return (
    <AlertDialog onOpenChange={(aberto) => { if (aberto) reset(); }}>
      <AlertDialogTrigger asChild>
        <Button variant="outline" size="sm" disabled={isPending}>Cancelar agendamento</Button>
      </AlertDialogTrigger>
      <AlertDialogContent onEscapeKeyDown={(event) => { if (isPending) event.preventDefault(); }}>
        <AlertDialogHeader>
          <AlertDialogTitle>Cancelar este agendamento?</AlertDialogTitle>
          <AlertDialogDescription>
            O horário de {horario} será liberado. O agendamento cancelado continuará no seu histórico.
          </AlertDialogDescription>
        </AlertDialogHeader>
        {error && <p role="alert" className="text-sm text-destructive">{error.message}</p>}
        <AlertDialogFooter>
          <AlertDialogCancel disabled={isPending}>Manter agendamento</AlertDialogCancel>
          <Button variant="destructive" disabled={isPending} onClick={() => mutate()}>
            {isPending ? 'Cancelando…' : error ? 'Tentar de novo' : 'Confirmar cancelamento'}
          </Button>
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  );
}

function Linha({ a, repetivel }: { a: MeuAgendamento; repetivel: boolean }) {
  const navigate = useNavigate();
  const atualizarAgendas = useAtualizarAgendas();
  const horario = a.data_hora && a.fuso_horario
    ? format(new TZDate(a.data_hora, a.fuso_horario), "d 'de' MMM 'de' yyyy, HH:mm", { locale: ptBR })
    : 'Sem data';
  const duracaoMinutos = a.data_hora && a.data_hora_fim
    ? Math.round((Date.parse(a.data_hora_fim) - Date.parse(a.data_hora)) / 60_000)
    : 0;
  const detalhes = servicosRegistrados.safeParse(a.servicos_registrados);
  const servicos = detalhes.success ? detalhes.data : [];
  const valor = servicos.reduce((total, item) => total + item.preco_cobrado, 0);

  return (
    <li className="flex flex-wrap items-center gap-3 p-4">
      <div className="min-w-0 flex-1">
        <p className="font-medium">
          {horario}
        </p>
        <p className="mt-0.5 text-sm text-muted-foreground">
          {a.barbearia_nome}
          {a.profissional_nome ? ` · ${a.profissional_nome}` : ''}
        </p>
      </div>

      {a.status && <Badge variant="secondary">{ROTULO_STATUS[a.status]}</Badge>}

      {a.barbearia_id && a.id && (
        <BotaoFavorito
          alvo={{ tipo: 'agendamento', barbeariaId: a.barbearia_id, agendamentoId: a.id }}
          rotulo="este agendamento"
        />
      )}

      {!repetivel && a.id && a.data_hora && (a.status === 'pendente' || a.status === 'confirmado') && (
        <>
          {a.fuso_horario && duracaoMinutos > 0 && (
            <RemarcarReserva key={'remarcar-' + a.data_hora} id={a.id} inicio={a.data_hora} horario={horario}
              fusoHorario={a.fuso_horario} aoRemarcar={atualizarAgendas} />
          )}
          <CancelarReserva key={'cancelar-' + a.data_hora} id={a.id} inicio={a.data_hora} horario={horario}
            aoCancelar={atualizarAgendas} />
        </>
      )}

      {repetivel && a.barbearia_slug && (
        <Button
          variant="outline"
          size="sm"
          className="gap-1.5"
          onClick={() =>
            // Repetir NÃO cria o agendamento: o horário original pode não estar
            // mais livre — a jornada do profissional, os bloqueios e o constraint
            // de sobreposição decidem isso. Levar direto à escolha de horário,
            // com barbearia e profissional já preenchidos, evita prometer algo
            // que o servidor recusaria logo em seguida.
            navigate(
              `/b/${a.barbearia_slug}/agendar?repetir=${a.id}${
                a.profissional_id ? `&profissional=${a.profissional_id}` : ''
              }`
            )
          }
        >
          <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
          Repetir
        </Button>
      )}
      <details className="w-full border-t pt-3 text-sm">
        <summary className="cursor-pointer font-medium">Ver detalhes</summary>
        <div className="mt-3 space-y-3">
          {a.status === 'pendente' && <p className="text-muted-foreground">A barbearia ainda precisa confirmar este horário.</p>}
          {duracaoMinutos > 0 && <p>Duração reservada: {duracaoMinutos} min</p>}
          {servicos.length > 0 ? (
            <>
              <ul className="space-y-1">
                {servicos.map((servico, indice) => (
                  <li key={indice} className="flex justify-between gap-3">
                    <span>{servico.nome ?? 'Serviço sem nome registrado'}</span>
                    <span className="shrink-0 tabular-nums">{formatarMoeda(servico.preco_cobrado)}</span>
                  </li>
                ))}
              </ul>
              <p className="font-medium">Valor registrado: {formatarMoeda(valor)}</p>
            </>
          ) : <p className="text-muted-foreground">Serviços e valores indisponíveis neste registro.</p>}
        </div>
      </details>
    </li>
  );
}

export default function MeusAgendamentos() {
  const { proximos, passados, isLoading, isError, error } = useMeusAgendamentos();

  if (isError) {
    return (
      <div className="rounded-xl border border-dashed p-8 text-center">
        <h1 className="mb-1 text-lg font-semibold">Não foi possível carregar</h1>
        <p className="text-sm text-muted-foreground">
          {(error as Error)?.message || 'Erro desconhecido.'}
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-8">
      <div>
        <h1 className="text-2xl font-bold tracking-tight">Meus agendamentos</h1>
        <p className="mt-1 text-sm text-muted-foreground">
          O que está marcado e tudo que já passou.
        </p>
      </div>

      {isLoading ? (
        <div className="space-y-2">
          <Skeleton className="h-16 w-full" />
          <Skeleton className="h-16 w-full" />
        </div>
      ) : proximos.length === 0 && passados.length === 0 ? (
        <EmptyState
          icon={CalendarDays}
          title="Você ainda não tem agendamentos"
          description="Quando marcar um atendimento, ele aparece aqui — e você pode repetir com um clique."
          action={
            <Button asChild>
              <Link to="/barbearias">Encontrar uma barbearia</Link>
            </Button>
          }
        />
      ) : (
        <>
          {proximos.length > 0 && (
            <section>
              <h2 className="mb-3 text-sm font-medium text-muted-foreground">Próximos</h2>
              <ul className="divide-y rounded-lg border">
                {proximos.map((a) => (
                  <Linha key={a.id} a={a} repetivel={false} />
                ))}
              </ul>
            </section>
          )}

          {passados.length > 0 && (
            <section>
              <h2 className="mb-3 text-sm font-medium text-muted-foreground">Histórico</h2>
              <ul className="divide-y rounded-lg border">
                {passados.map((a) => (
                  <Linha key={a.id} a={a} repetivel />
                ))}
              </ul>
            </section>
          )}
        </>
      )}
    </div>
  );
}
