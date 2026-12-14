import { TZDate } from '@date-fns/tz';
import { describe, expect, it } from 'vitest';
import { periodoDaAgenda } from './dia-da-barbearia';

describe('Agenda de Manaus na virada de domingo para segunda', () => {
  const domingo = new TZDate('2029-01-01T03:30:00Z', 'America/Manaus');
  const segunda = new TZDate('2029-01-01T04:30:00Z', 'America/Manaus');

  it.each(['calendar', 'list', 'kanban', 'weekly', 'monthly', 'yearly'] as const)(
    '%s separa os períodos exatamente à meia-noite',
    visao => {
      const anterior = periodoDaAgenda(domingo, visao);
      const seguinte = periodoDaAgenda(segunda, visao);
      expect(anterior.end).toBe('2029-01-01T04:00:00.000Z');
      expect(seguinte.start).toBe(anterior.end);
    }
  );
});
