import { lerOfertaDeReserva, type OfertaDeReserva } from './oferta-reserva';

export interface RetomadaDeReserva {
  slug: string;
  servicoIds: string[];
  profissionalId: string;
  horario: number;
  criadoEm: number;
  oferta?: OfertaDeReserva;
}

const VALIDADE_MS = 30 * 60_000;

export function lerRetomadaDeReserva(state: unknown, agora = Date.now()): RetomadaDeReserva | null {
  if (!state || typeof state !== 'object' || !('reserva' in state)) return null;
  const reserva = state.reserva as Partial<RetomadaDeReserva> | null;
  if (
    !reserva ||
    typeof reserva.slug !== 'string' || !/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(reserva.slug) ||
    !Array.isArray(reserva.servicoIds) || !reserva.servicoIds.length ||
    !reserva.servicoIds.every((id) => typeof id === 'string' && id.length > 0) ||
    new Set(reserva.servicoIds).size !== reserva.servicoIds.length ||
    typeof reserva.profissionalId !== 'string' || !reserva.profissionalId ||
    typeof reserva.horario !== 'number' || !Number.isFinite(new Date(reserva.horario).getTime()) ||
    typeof reserva.criadoEm !== 'number' || !Number.isFinite(reserva.criadoEm) ||
    reserva.criadoEm > agora || agora - reserva.criadoEm >= VALIDADE_MS
  ) return null;

  const { slug, servicoIds, profissionalId, horario, criadoEm } = reserva;
  const oferta = lerOfertaDeReserva(reserva.oferta, servicoIds);
  return { slug, servicoIds, profissionalId, horario, criadoEm, ...(oferta && { oferta }) };
}
