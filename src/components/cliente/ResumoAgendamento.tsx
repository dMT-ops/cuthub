import { tz } from '@date-fns/tz';
import { differenceInCalendarDays } from 'date-fns';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import type { Database } from '@/types/database.types';

const ROTULO_STATUS: Record<Database['public']['Enums']['status_agendamento'], string> = {
  pendente: 'Aguardando confirmação',
  confirmado: 'Confirmado',
  em_atendimento: 'Em atendimento',
  concluido: 'Concluído',
  cancelado: 'Cancelado',
  faltou: 'Não compareceu',
};

type Reserva = Database['public']['Views']['meus_agendamentos']['Row'];

export function SituacaoReserva({ reserva, agora }: { reserva: Reserva; agora?: number }) {
  const { status, data_hora, fuso_horario } = reserva;
  const dias = agora && data_hora && fuso_horario
    ? differenceInCalendarDays(new Date(data_hora), new Date(agora), { in: tz(fuso_horario) })
    : null;

  return (
    <span className="flex flex-wrap gap-2">
      {(dias === 0 || dias === 1) && <Badge>{dias === 0 ? 'Hoje' : 'Amanhã'}</Badge>}
      {status && <Badge variant="secondary">{ROTULO_STATUS[status]}</Badge>}
    </span>
  );
}

export function FalhaAgendamentos({ isPaused, isFetching, refetch }: {
  isPaused: boolean;
  isFetching: boolean;
  refetch: () => void;
}) {
  return (
    <div role="alert" className="space-y-3 rounded-xl border border-dashed p-6 text-center">
      <p className="font-medium">
        {isPaused ? 'Aguardando conexão para consultar seus agendamentos.' : 'Não foi possível carregar seus agendamentos.'}
      </p>
      {!isPaused && (
        <Button variant="outline" disabled={isFetching} onClick={() => refetch()}>
          {isFetching ? 'Consultando…' : 'Tentar de novo'}
        </Button>
      )}
    </div>
  );
}
