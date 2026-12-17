import { format } from 'date-fns';
import { TZDate } from '@date-fns/tz';
import { supabase } from '@/lib/supabase';

export const disponibilidadeService = {
  async consultar(barbeariaId: string, profissionalId: string, dia: Date, minutos: number, agendamentoId?: string) {
    const { data, error } = await supabase.rpc('horarios_do_balcao', {
      p_barbearia_id: barbeariaId,
      p_profissional_id: profissionalId,
      p_dia: format(dia, 'yyyy-MM-dd'),
      p_minutos: minutos,
      p_agendamento_id: agendamentoId,
    }).single();
    if (error) throw new Error('Não foi possível consultar a disponibilidade da agenda.');
    return {
      semJornada: data.sem_jornada,
      horarios: data.horarios.map((inicio) =>
        dia instanceof TZDate ? new TZDate(inicio, dia.timeZone) : new Date(inicio)),
    };
  },
};
