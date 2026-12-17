import { useQuery } from '@tanstack/react-query';
import { format } from 'date-fns';
import { TZDate } from '@date-fns/tz';
import { disponibilidadeService } from '@/services/disponibilidade.service';

/**
 * Horários livres de um profissional em um dia, para um atendimento de duração conhecida.
 *
 * A consulta é indexada por profissional e dia no fuso usado para buscar a ocupação.
 * O banco considera a duração original ao remarcar.
 */
export function useDisponibilidade(
  barbeariaId: string | null | undefined,
  profissionalId: string | null | undefined,
  dia: Date | null,
  duracaoMinutos: number,
  ignorarAgendamentoId?: string
) {
  const diaChave = dia ? format(dia, 'yyyy-MM-dd') : null;
  const fusoHorario = dia instanceof TZDate ? dia.timeZone : null;

  const query = useQuery({
    queryKey: ['disponibilidade', barbeariaId, profissionalId, diaChave, fusoHorario, duracaoMinutos, ignorarAgendamentoId],
    queryFn: () => disponibilidadeService.consultar(barbeariaId!, profissionalId!, dia!, duracaoMinutos, ignorarAgendamentoId),
    staleTime: 0,
    enabled: !!barbeariaId && !!profissionalId && !!dia,
  });

  return {
    horarios: query.data?.horarios ?? [],
    semJornada: query.data?.semJornada ?? false,
    isLoading: query.isLoading,
    isError: query.isError,
    error: query.error,
  };
}
