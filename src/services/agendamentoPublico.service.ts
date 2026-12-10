import { supabase } from '@/lib/supabase';
import type { Intervalo } from '@/lib/disponibilidade';
import { lerOfertaDeReserva, type OfertaDeReserva } from '@/lib/oferta-reserva';

export interface OcupacaoDoDia {
  jornada: { hora_inicio: string; hora_fim: string }[];
  ocupados: Intervalo[];
}

export interface PedidoDeAgendamento {
  barbeariaId: string;
  profissionalId: string;
  servicoIds: string[];
  dataHora: Date;
  observacoes?: string | null;
  oferta: OfertaDeReserva;
}

export class HorarioPublicoIndisponivel extends Error {}
export class ResultadoDeReservaIncerto extends Error {}
export class OfertaDeReservaAlterada extends Error {
  readonly oferta: OfertaDeReserva;

  constructor(oferta: OfertaDeReserva) {
    super('Revise as alterações antes de confirmar.');
    this.oferta = oferta;
  }
}

/**
 * O agendamento pelo lado de fora passa inteiro por RPC, e não pelas tabelas.
 *
 * Não é preferência de estilo: o cliente **não consegue** ler `horario_trabalho`,
 * `bloqueio` nem `servico`, e **não consegue** inserir em `agendamento` — todas
 * as policies são `barbearia_id = get_barbearia_do_usuario()` e ele não pertence
 * a barbearia nenhuma. Medido antes de escrever (ver `00019`).
 *
 * As funções do banco são a fronteira: elas validam catálogo, profissional,
 * serviços, jornada e bloqueio e registram o resultado de cada tentativa.
 */
export const agendamentoPublicoService = {
  /**
   * Jornada e intervalos ocupados de um profissional no dia.
   *
   * Devolve o mesmo formato de `disponibilidade.service.obterOcupacaoDoDia`, o
   * que permite reaproveitar `gerarHorariosDisponiveis` — função pura já usada
   * pelo painel — em vez de reimplementar a geração de horários.
   */
  async obterOcupacao(profissionalId: string, dia: Date): Promise<OcupacaoDoDia> {
    const inicio = new Date(dia);
    inicio.setHours(0, 0, 0, 0);
    const fim = new Date(dia);
    fim.setHours(23, 59, 59, 999);

    const { data, error } = await supabase.rpc('ocupacao_publica', {
      p_profissional_id: profissionalId,
      // O dia da semana sai do fuso do navegador, como o painel já faz.
      p_dia_semana: dia.getDay(),
      p_inicio: inicio.toISOString(),
      p_fim: fim.toISOString(),
    });

    if (error) throw new Error(`Falha ao consultar os horários: ${error.message}`);

    const bruto = (data ?? {}) as {
      jornada?: { hora_inicio: string; hora_fim: string }[];
      ocupados?: { inicio: string; fim: string }[];
    };

    return {
      jornada: bruto.jornada ?? [],
      ocupados: (bruto.ocupados ?? []).map((o) => ({
        inicio: new Date(o.inicio),
        fim: new Date(o.fim),
      })),
    };
  },

  async consultarTentativa(tentativaId: string): Promise<string | null> {
    const { data, error } = await supabase
      .rpc('consultar_tentativa_de_reserva', { p_tentativa_id: tentativaId })
      .abortSignal(AbortSignal.timeout(15_000));
    if (error) throw new ResultadoDeReservaIncerto();
    return data;
  },

  async agendar(pedido: PedidoDeAgendamento, tentativaId: string): Promise<string> {
    const { data, error, status } = await supabase.rpc('agendar_com_oferta', {
      p_tentativa_id: tentativaId,
      p_barbearia_id: pedido.barbeariaId,
      p_profissional_id: pedido.profissionalId,
      p_servico_ids: pedido.servicoIds,
      p_data_hora: pedido.dataHora.toISOString(),
      p_oferta: pedido.oferta,
      p_observacoes: pedido.observacoes ?? undefined,
    }).abortSignal(AbortSignal.timeout(15_000));

    if (error) {
      if (error.code === 'PT409' && error.message === 'Oferta da reserva mudou') {
        let detalhes: unknown;
        try { detalhes = JSON.parse(error.details); } catch { /* Resposta sem dados utilizáveis. */ }
        const oferta = lerOfertaDeReserva(detalhes, pedido.servicoIds);
        if (oferta) throw new OfertaDeReservaAlterada(oferta);
        throw new Error('A oferta mudou. Atualize a página para consultar o preço e a duração.');
      }
      if (status === 0 || status === 408 || status >= 500) throw new ResultadoDeReservaIncerto();
      if (error.code === '23P01') {
        throw new HorarioPublicoIndisponivel('Este horário acabou de ser ocupado. Escolha outro.');
      }
      const horarioInvalido = HORARIOS_INVALIDOS.find(([trecho]) => error.message.includes(trecho));
      if (horarioInvalido) throw new HorarioPublicoIndisponivel(horarioInvalido[1]);
      throw new Error(traduzir(error.message));
    }
    if (!data) throw new ResultadoDeReservaIncerto();
    return data;
  },
};

/**
 * As mensagens vêm do `RAISE EXCEPTION` do Postgres, sem acentuação para não
 * depender do encoding do banco. Aqui viram texto de produto — mesmo padrão de
 * `acessos.service.ts` e do tratamento da constraint em `agendamentos.service.ts`.
 */
const HORARIOS_INVALIDOS: Array<[string, string]> = [
  ['agendamento_sem_sobreposicao', 'Este horário acabou de ser ocupado. Escolha outro.'],
  ['Escolha um horario no futuro', 'Escolha um horário no futuro.'],
  ['Horario fora da jornada', 'Este profissional não atende nesse horário.'],
  ['Horario indisponivel nesta barbearia', 'Este horário não está disponível.'],
];

const MENSAGENS: Array<[string, string]> = [
  ['Agendamento desta tentativa foi removido', 'O agendamento desta tentativa foi removido. Confira em Meus agendamentos.'],
  ['Selecione ao menos um servico', 'Selecione ao menos um serviço.'],
  ['Algum servico selecionado nao esta disponivel', 'Algum serviço escolhido não está mais disponível.'],
  ['Profissional indisponivel', 'Este profissional não está disponível nesta barbearia.'],
  ['Esta barbearia nao esta aceitando agendamentos', 'Esta barbearia não está aceitando agendamentos pelo site.'],
  ['Autenticacao obrigatoria', 'Entre na sua conta para agendar.'],
  ['permission denied', 'Entre na sua conta para agendar.'],
];

function traduzir(mensagem: string): string {
  const achado = MENSAGENS.find(([trecho]) => mensagem.includes(trecho));
  return achado ? achado[1] : mensagem;
}
