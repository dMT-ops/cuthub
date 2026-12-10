export type OfertaDeReserva = Record<string, {
  precoCentavos: number;
  duracaoMinutos: number;
}>;

export function lerOfertaDeReserva(valor: unknown, servicoIds: string[]): OfertaDeReserva | null {
  if (!valor || typeof valor !== 'object' || Object.keys(valor).length !== servicoIds.length) return null;
  const oferta = valor as OfertaDeReserva;
  const valida = servicoIds.every((id) => {
    const item = Object.hasOwn(oferta, id) ? oferta[id] : undefined;
    return item && Number.isSafeInteger(item.precoCentavos) && item.precoCentavos >= 0 &&
      Number.isSafeInteger(item.duracaoMinutos) && item.duracaoMinutos > 0;
  });
  return valida ? oferta : null;
}
