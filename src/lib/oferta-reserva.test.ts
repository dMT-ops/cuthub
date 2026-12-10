import { describe, expect, it } from 'vitest';
import { lerOfertaDeReserva } from './oferta-reserva';

describe('lerOfertaDeReserva', () => {
  const oferta = { corte: { precoCentavos: 3500, duracaoMinutos: 30 } };

  it('aceita exatamente os serviços solicitados', () => {
    expect(lerOfertaDeReserva(oferta, ['corte'])).toEqual(oferta);
    expect(lerOfertaDeReserva(oferta, ['corte', 'barba'])).toBeNull();
    expect(lerOfertaDeReserva({ ...oferta, barba: oferta.corte }, ['corte'])).toBeNull();
  });

  it('rejeita preço fracionado em centavos, duração inválida e valores ausentes', () => {
    expect(lerOfertaDeReserva({ corte: { precoCentavos: 0.5, duracaoMinutos: 30 } }, ['corte'])).toBeNull();
    expect(lerOfertaDeReserva({ corte: { precoCentavos: 3500, duracaoMinutos: 0 } }, ['corte'])).toBeNull();
    expect(lerOfertaDeReserva(undefined, ['corte'])).toBeNull();
  });
});
