import { TZDate } from '@date-fns/tz';
import { addDays, addMonths, addYears, format, isValid, startOfDay, startOfMonth, startOfWeek, startOfYear } from 'date-fns';

// Mesmo fuso dos alertas administrativos do cron.
export const FUSO_PLATAFORMA = 'America/Sao_Paulo';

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

  const { start, end } = periodoDaAgenda(meioDia, 'calendar');
  return { inicio: start, fim: end };
}

export function periodoDaAgenda(data: TZDate, visao: 'calendar' | 'list' | 'kanban' | 'weekly' | 'monthly' | 'yearly') {
  let inicio = startOfDay(data);
  let fim = addDays(data, 1);
  if (visao === 'weekly') {
    inicio = startOfWeek(data, { weekStartsOn: 1 });
    fim = addDays(inicio, 7);
  } else if (visao === 'monthly') {
    inicio = startOfMonth(data);
    fim = addMonths(inicio, 1);
  } else if (visao === 'yearly') {
    inicio = startOfYear(data);
    fim = addYears(inicio, 1);
  }
  return {
    start: new Date(inicio.getTime()).toISOString(),
    end: new Date(startOfDay(fim).getTime()).toISOString(),
  };
}
