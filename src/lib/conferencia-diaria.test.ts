import { describe, expect, it } from 'vitest';
import { diaDaBarbearia, periodoDaConferencia } from './conferencia-diaria';

describe('conferência diária', () => {
  it('usa o dia da barbearia mesmo quando o calendário UTC já virou', () => {
    expect(diaDaBarbearia(new Date('2026-12-10T02:59:00Z'), 'America/Sao_Paulo'))
      .toBe('2026-12-09');
    expect(periodoDaConferencia('2026-12-09', 'America/Sao_Paulo')).toEqual({
      inicio: '2026-12-09T03:00:00.000Z',
      fim: '2026-12-10T03:00:00.000Z',
    });
  });

  it.each([
    ['2026-03-08', '2026-03-08T05:00:00.000Z', '2026-03-09T04:00:00.000Z'],
    ['2026-11-01', '2026-11-01T04:00:00.000Z', '2026-11-02T05:00:00.000Z'],
  ])('respeita a mudança de horário de verão em %s', (dia, inicio, fim) => {
    expect(periodoDaConferencia(dia, 'America/New_York')).toEqual({ inicio, fim });
  });

  it('rejeita data inexistente e campo vazio', () => {
    expect(periodoDaConferencia('2026-02-30', 'America/Sao_Paulo')).toBeNull();
    expect(periodoDaConferencia('', 'America/Sao_Paulo')).toBeNull();
  });
});
