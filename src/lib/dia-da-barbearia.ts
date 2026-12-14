import { TZDate } from '@date-fns/tz';
import { addDays, format, isValid, startOfDay } from 'date-fns';

export function diaDaBarbearia(instante: Date, fusoHorario: string): string | null {
  const data = new TZDate(instante.getTime(), fusoHorario);
  return isValid(data) ? format(data, 'yyyy-MM-dd') : null;
}

/** Intervalo [início, fim) para incluir até o último microssegundo do dia. */
export function periodoDoDiaDaBarbearia(dia: string, fusoHorario: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dia)) return null;
  const [ano, mes, diaDoMes] = dia.split('-').map(Number);
  const meioDia = new TZDate(ano, mes - 1, diaDoMes, 12, fusoHorario);
  if (!isValid(meioDia) || format(meioDia, 'yyyy-MM-dd') !== dia) return null;

  return {
    inicio: new Date(startOfDay(meioDia).getTime()).toISOString(),
    // Use o próximo dia do calendário, inclusive em dias com 23 ou 25 horas.
    fim: new Date(startOfDay(addDays(meioDia, 1)).getTime()).toISOString(),
  };
}
