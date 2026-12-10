import { describe, expect, it } from 'vitest';
import { lerRetomadaDeReserva } from './agendamento-retomada';

const agora = Date.UTC(2026, 11, 9, 12);
const reserva = {
  slug: 'barbearia-teste',
  servicoIds: ['servico'],
  profissionalId: 'profissional',
  horario: agora + 3_600_000,
  criadoEm: agora,
};

describe('retomada de reserva', () => {
  it('lê as escolhas válidas do estado de navegação', () => {
    expect(lerRetomadaDeReserva({ reserva }, agora)).toEqual(reserva);
  });

  it('descarta a intenção após 30 minutos', () => {
    expect(lerRetomadaDeReserva({ reserva }, agora + 30 * 60_000)).toBeNull();
  });

  it('preserva as escolhas se o horário já passou, para a tela pedir outro', () => {
    expect(lerRetomadaDeReserva({ reserva: { ...reserva, horario: agora - 60_000 } }, agora))
      .toMatchObject({ servicoIds: reserva.servicoIds, horario: agora - 60_000 });
  });

  it.each([
    { slug: '../login' },
    { slug: 'https://example.com' },
    { servicoIds: [] },
    { servicoIds: ['servico', 'servico'] },
    { profissionalId: '' },
    { horario: Number.NaN },
    { criadoEm: agora + 1 },
  ])('descarta estado de navegação inválido (%j)', (override) => {
    expect(lerRetomadaDeReserva({ reserva: { ...reserva, ...override } }, agora)).toBeNull();
  });
});
