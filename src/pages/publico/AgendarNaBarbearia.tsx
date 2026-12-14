import { TZDate } from '@date-fns/tz';
import { useEffect, useMemo, useRef, useState } from 'react';
import { Link, useLocation, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { addDays, format, isSameDay, startOfDay } from 'date-fns';
import { ptBR } from 'date-fns/locale';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Check, Clock, LogIn, Scissors } from 'lucide-react';
import { toast } from 'sonner';

import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Skeleton } from '@/components/ui/skeleton';
import { useAuth } from '@/lib/auth/AuthContext';
import { usePerfilPublico } from '@/hooks/useCatalogo';
import { useMeusAgendamentos } from '@/hooks/useMeusAgendamentos';
import {
  agendamentoPublicoService, HorarioPublicoIndisponivel, OfertaDeReservaAlterada, ResultadoDeReservaIncerto,
} from '@/services/agendamentoPublico.service';
import { gerarHorariosDisponiveis } from '@/lib/disponibilidade';
import { lerRetomadaDeReserva } from '@/lib/agendamento-retomada';
import type { OfertaDeReserva } from '@/lib/oferta-reserva';

const MOEDA = new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' });
const DIAS_OFERECIDOS = 14;

type Passo = 'servicos' | 'profissional' | 'horario' | 'confirmar';

export default function AgendarNaBarbearia() {
  const { slug } = useParams<{ slug: string }>();
  return <FormularioDeReserva key={slug} slug={slug} />;
}

function FormularioDeReserva({ slug }: { slug: string | undefined }) {
  const [params] = useSearchParams();
  const { pathname, search, state } = useLocation();
  const navigate = useNavigate();
  const { user } = useAuth();
  const { perfil, naoEncontrada, isLoading } = usePerfilPublico(slug);
  const { agendamentos } = useMeusAgendamentos();

  const [retomada] = useState(() => {
    const reserva = lerRetomadaDeReserva(state);
    return reserva?.slug === slug ? reserva : null;
  });
  const [horarioParaRevalidar, setHorarioParaRevalidar] = useState(retomada?.horario ?? null);
  const [aviso, setAviso] = useState('');
  const destinoDoFoco = useRef<HTMLHeadingElement>(null);
  const [servicoIds, setServicoIds] = useState<string[]>(retomada?.servicoIds ?? []);
  // `null` significa "ainda não escolhi". O profissional efetivo pode vir da
  // URL do "Repetir" — ver `profissionalEfetivo` abaixo.
  const [profissionalId, setProfissionalId] = useState<string | null>(retomada?.profissionalId ?? null);
  const fuso = perfil?.barbearia.fuso_horario;
  const [diaSelecionado, setDia] = useState<Date | null>(null);
  const dia = useMemo(() => diaSelecionado ?? startOfDay(
    new TZDate(Math.max(retomada?.horario ?? 0, new Date().getTime()), fuso ?? 'UTC')
  ), [diaSelecionado, retomada, fuso]);
  const [horario, setHorario] = useState<Date | null>(null);
  const [observacoes, setObservacoes] = useState('');
  const [passo, setPasso] = useState<Passo>(retomada ? 'horario' : 'servicos');
  const [enviando, setEnviando] = useState(false);
  const [tentativaIncerta, setTentativaIncerta] = useState<{ id: string; usuarioId: string } | null>(null);
  const [falhaNaVerificacao, setFalhaNaVerificacao] = useState(false);
  const [ofertaExibida, setOfertaExibida] = useState<OfertaDeReserva | null>(null);
  const [ofertaAnterior, setOfertaAnterior] = useState<OfertaDeReserva | null>(null);

  useEffect(() => {
    if (retomada && state) void navigate(pathname + search, { replace: true, preventScrollReset: true });
  }, [navigate, pathname, retomada, search, state]);

  useEffect(() => {
    if (aviso) destinoDoFoco.current?.focus();
  }, [aviso]);

  const cor = perfil?.barbearia.cor_primaria ?? undefined;
  const repetirId = params.get('repetir');
  const profissionalDaUrl = params.get('profissional');

  // "Repetir" chega como `?repetir=<id>&profissional=<id>`. O profissional vem
  // pré-escolhido — DERIVADO durante o render, não gravado por efeito: gravar
  // em estado exigiria um setState dentro de useEffect e um guard para não
  // reescrever a escolha do usuário depois.
  //
  // O horário original NÃO é reaproveitado: ele pode não estar mais livre, e
  // oferecer um encaixe inexistente viraria recusa logo depois do clique.
  const profissionalSugerido = useMemo(() => {
    if (!perfil) return null;
    const original = agendamentos.find((a) => a.id === repetirId);
    const alvo = profissionalDaUrl ?? original?.profissional_id ?? null;
    return alvo && perfil.profissionais.some((p) => p.id === alvo) ? alvo : null;
  }, [perfil, agendamentos, repetirId, profissionalDaUrl]);

  const profissionalEfetivo = profissionalId ?? profissionalSugerido;
  const veioDoRepetir = !profissionalId && !!profissionalSugerido;

  const servicosEscolhidos = useMemo(
    () => (perfil?.servicos ?? []).filter((s) => s.id && servicoIds.includes(s.id)),
    [perfil, servicoIds]
  );

  const ofertaAtual: OfertaDeReserva = Object.fromEntries(servicosEscolhidos.flatMap((s) => s.id ? [[s.id, {
    precoCentavos: Math.round(Number(s.preco ?? 0) * 100),
    duracaoMinutos: s.duracao_minutos ?? 0,
  }]] : []));
  const duracaoTotal = Object.values(ofertaAtual).reduce((t, s) => t + s.duracaoMinutos, 0);
  const ofertaDoResumo = ofertaExibida ?? ofertaAtual;
  const duracaoDoResumo = Object.values(ofertaDoResumo).reduce((t, s) => t + s.duracaoMinutos, 0);
  const precoTotal = Object.values(ofertaDoResumo).reduce((t, s) => t + s.precoCentavos, 0) / 100;
  const mudancas = servicosEscolhidos.flatMap((s) => {
    const antes = s.id && ofertaAnterior?.[s.id];
    const depois = s.id && ofertaDoResumo[s.id];
    if (!antes || !depois) return [];
    const itens: string[] = [];
    if (antes.precoCentavos !== depois.precoCentavos) {
      itens.push(`${s.nome}: preço de ${MOEDA.format(antes.precoCentavos / 100)} para ${MOEDA.format(depois.precoCentavos / 100)}`);
    }
    if (antes.duracaoMinutos !== depois.duracaoMinutos) {
      itens.push(`${s.nome}: duração de ${antes.duracaoMinutos} min para ${depois.duracaoMinutos} min`);
    }
    return itens;
  });
  const detalhesDaOferta = mudancas.length > 0 && (
    <div role="status" className="mb-3 rounded-md border p-3 text-sm">
      <p className="font-medium">As condições da reserva mudaram</p>
      <ul className="mt-1 list-disc space-y-1 pl-5">
        {mudancas.map((mudanca) => <li key={mudanca}>{mudanca}</li>)}
      </ul>
    </div>
  );

  const selecaoValida = !!profissionalEfetivo &&
    perfil?.profissionais.some((p) => p.id === profissionalEfetivo) &&
    servicosEscolhidos.length > 0 && servicosEscolhidos.length === servicoIds.length;
  const ocupacao = useQuery({
    queryKey: ['ocupacao_publica', profissionalEfetivo, dia.toISOString()],
    queryFn: () => agendamentoPublicoService.obterOcupacao(profissionalEfetivo!, dia),
    enabled: !!fuso && !!selecaoValida,
    refetchOnMount: retomada ? 'always' : undefined,
  });

  const horarios = useMemo(() => {
    if (!ocupacao.data || duracaoTotal <= 0) return [];
    // Mesma função pura que o painel usa para gerar a grade — sem duplicar a
    // regra de disponibilidade do lado de fora.
    return gerarHorariosDisponiveis({
      dia,
      jornada: ocupacao.data.jornada,
      ocupados: ocupacao.data.ocupados,
      duracaoMinutos: duracaoTotal,
    });
  }, [ocupacao.data, dia, duracaoTotal]);

  const queryClient = useQueryClient();

  // Um horário restaurado só vira seleção após uma consulta feita nesta montagem.
  if (horarioParaRevalidar !== null && perfil) {
    if (!selecaoValida) {
      setHorarioParaRevalidar(null);
      setServicoIds(servicosEscolhidos.flatMap((s) => s.id ? [s.id] : []));
      if (!perfil.profissionais.some((p) => p.id === profissionalId)) setProfissionalId(null);
      setPasso('servicos');
      setAviso('Sua seleção mudou. Confira os serviços e o profissional antes de escolher um horário.');
    } else if (ocupacao.isSuccess && ocupacao.isFetchedAfterMount && !ocupacao.isFetching) {
      const disponivel = horarios.find((h) => h.getTime() === horarioParaRevalidar);
      setHorarioParaRevalidar(null);
      setOfertaAnterior(retomada?.oferta ?? null);
      if (disponivel) {
        setHorario(disponivel);
        setOfertaExibida(ofertaAtual);
        setPasso('confirmar');
        setAviso('Suas escolhas foram recuperadas. Confira antes de confirmar.');
      } else {
        setAviso('O horário escolhido não está mais disponível. Escolha outro horário.');
      }
    }
  }

  const limparHorario = () => {
    setHorario(null);
    setOfertaExibida(null);
    setHorarioParaRevalidar(null);
    setAviso('');
  };

  const confirmar = async () => {
    if (enviando || !user || !perfil?.barbearia.id || !profissionalEfetivo || !horario || !ofertaExibida) return;
    const tentativa = tentativaIncerta ?? { id: crypto.randomUUID(), usuarioId: user.id };
    if (tentativa.usuarioId !== user.id) return;
    setEnviando(true);
    setFalhaNaVerificacao(false);
    try {
      const reservaExistente = tentativaIncerta
        ? await agendamentoPublicoService.consultarTentativa(tentativa.id)
        : null;
      if (!reservaExistente) {
        await agendamentoPublicoService.agendar({
          barbeariaId: perfil.barbearia.id,
          profissionalId: profissionalEfetivo,
          servicoIds,
          dataHora: horario,
          observacoes: observacoes.trim() || null,
          oferta: ofertaExibida,
        }, tentativa.id);
      }
      // Sem isso, a lista de Meus agendamentos abre com o cache anterior e o
      // agendamento recém-criado só aparece depois de recarregar a página.
      await queryClient.invalidateQueries({ queryKey: ['meus_agendamentos'] });
      void queryClient.invalidateQueries({ queryKey: ['ocupacao_publica'] });
      toast.success(reservaExistente
        ? 'Sua reserva já foi registrada. Acompanhe em Meus agendamentos.'
        : 'Solicitação enviada. Acompanhe em Meus agendamentos.');
      navigate('/minha-conta/agendamentos');
    } catch (err) {
      if (err instanceof ResultadoDeReservaIncerto) {
        setTentativaIncerta(tentativa);
        setFalhaNaVerificacao(!!tentativaIncerta);
        return;
      }
      setTentativaIncerta(null);
      if (err instanceof OfertaDeReservaAlterada) {
        setOfertaAnterior(ofertaExibida);
        setOfertaExibida(err.oferta);
        queryClient.setQueryData<typeof perfil>(['perfil_publico', slug], (atual) => atual && ({
          ...atual,
          servicos: atual.servicos.map((s) => {
            const item = s.id && err.oferta[s.id];
            return item ? { ...s, preco: item.precoCentavos / 100, duracao_minutos: item.duracaoMinutos } : s;
          }),
        }));
        const consulta = await ocupacao.refetch();
        const novaDuracao = Object.values(err.oferta).reduce((t, s) => t + s.duracaoMinutos, 0);
        const horarioCabe = consulta.isSuccess && gerarHorariosDisponiveis({
          dia,
          jornada: consulta.data.jornada,
          ocupados: consulta.data.ocupados,
          duracaoMinutos: novaDuracao,
        }).some((h) => h.getTime() === horario.getTime());
        if (horarioCabe) {
          setAviso('Confira os novos dados antes de confirmar.');
        } else {
          setHorario(null);
          setPasso('horario');
          setAviso(consulta.isError
            ? 'Verifique a disponibilidade antes de escolher o horário novamente.'
            : 'O horário escolhido não comporta a reserva atual. Escolha outro horário.');
        }
      } else if (err instanceof HorarioPublicoIndisponivel) {
        setHorario(null);
        setPasso('horario');
        setAviso(err.message);
        void ocupacao.refetch();
      } else {
        toast.error(err instanceof Error ? err.message : 'Não foi possível confirmar o agendamento');
      }
    } finally {
      setEnviando(false);
    }
  };

  if (isLoading) {
    return (
      <div className="mx-auto max-w-2xl space-y-4 p-6">
        <Skeleton className="h-8 w-48" />
        <Skeleton className="h-40 w-full" />
      </div>
    );
  }

  if (naoEncontrada || !perfil) {
    return (
      <div className="flex min-h-screen items-center justify-center p-6">
        <div className="w-full max-w-md space-y-4 rounded-lg border bg-card p-6 text-center">
          <h1 className="text-xl font-semibold">Barbearia não encontrada</h1>
          <Button asChild>
            <Link to="/barbearias">Ver o catálogo</Link>
          </Button>
        </div>
      </div>
    );
  }

  if (!fuso) return <p role="alert">Não foi possível consultar o fuso da barbearia. Recarregue a página.</p>;
  const dias = Array.from({ length: DIAS_OFERECIDOS }, (_, i) => addDays(startOfDay(TZDate.tz(fuso)), i));

  return (
    <div className="min-h-screen bg-background">
      <header className="sticky top-0 z-40 border-b bg-background/90 backdrop-blur">
        <div className="mx-auto flex h-16 max-w-2xl items-center gap-3 px-4">
          <Button variant="ghost" size="icon" onClick={() => navigate(`/b/${slug}`)} aria-label="Voltar">
            <ArrowLeft className="h-4 w-4" aria-hidden="true" />
          </Button>
          <div className="min-w-0">
            <p className="truncate font-semibold">{perfil.barbearia.nome}</p>
            <p className="text-xs text-muted-foreground">Agendar atendimento</p>
          </div>
        </div>
      </header>

      <main className="mx-auto max-w-2xl space-y-6 px-4 py-6">
        <fieldset className="min-w-0 space-y-6" disabled={enviando || !!tentativaIncerta}>
        {aviso && <p role="status" className="sr-only">{aviso}</p>}
        {/* ---------------- Passo 1: serviços ---------------- */}
        <section>
          <h2 ref={passo === 'servicos' ? destinoDoFoco : undefined} tabIndex={-1} className="mb-3 flex scroll-mt-20 items-center gap-2 text-sm font-medium text-muted-foreground">
            <Scissors className="h-4 w-4" aria-hidden="true" /> 1. O que você quer fazer
          </h2>

          {perfil.servicos.length === 0 ? (
            <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">
              Esta barbearia ainda não publicou serviços.
            </p>
          ) : (
            <ul className="divide-y rounded-lg border">
              {perfil.servicos.map((s) => {
                const marcado = !!s.id && servicoIds.includes(s.id);
                return (
                  <li key={s.id}>
                    <button
                      type="button"
                      className="flex w-full items-center gap-3 p-4 text-left transition-colors hover:bg-muted/40"
                      aria-pressed={marcado}
                      onClick={() => {
                        if (!s.id) return;
                        setServicoIds((atual) =>
                          atual.includes(s.id!) ? atual.filter((x) => x !== s.id) : [...atual, s.id!]
                        );
                        // Trocar de serviço muda a duração, e a duração decide
                        // quais horários cabem. Manter o horário escolhido aqui
                        // ofereceria um encaixe que já não existe.
                        limparHorario();
                        setOfertaAnterior(null);
                      }}
                    >
                      <span
                        className={`flex h-5 w-5 shrink-0 items-center justify-center rounded border ${
                          marcado ? 'border-primary bg-primary text-primary-foreground' : ''
                        }`}
                        style={marcado && cor ? { backgroundColor: cor, borderColor: cor, color: '#0a0a0a' } : undefined}
                      >
                        {marcado && <Check className="h-3 w-3" aria-hidden="true" />}
                      </span>
                      <span className="min-w-0 flex-1">
                        <span className="block font-medium">{s.nome}</span>
                        {s.duracao_minutos != null && (
                          <span className="text-xs text-muted-foreground">{s.duracao_minutos} min</span>
                        )}
                      </span>
                      <span className="tabular-nums">
                        {s.preco != null ? MOEDA.format(Number(s.preco)) : '—'}
                      </span>
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </section>

        {/* ---------------- Passo 2: profissional ---------------- */}
        {servicoIds.length > 0 && (
          <section>
            <h2 className="mb-3 text-sm font-medium text-muted-foreground">2. Com quem</h2>
            {perfil.profissionais.length === 0 ? (
              <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">
                Esta barbearia ainda não publicou a equipe.
              </p>
            ) : (
              <div className="grid gap-3 sm:grid-cols-2">
                {perfil.profissionais.map((p) => {
                  const ativo = profissionalEfetivo === p.id;
                  return (
                    <button
                      key={p.id}
                      type="button"
                      aria-pressed={ativo}
                      onClick={() => {
                        setProfissionalId(p.id ?? null);
                        limparHorario();
                        setPasso('horario');
                      }}
                      className={`flex items-center gap-3 rounded-lg border p-4 text-left transition-colors ${
                        ativo ? 'border-primary' : 'hover:bg-muted/40'
                      }`}
                      style={ativo && cor ? { borderColor: cor } : undefined}
                    >
                      {p.avatar_url ? (
                        <img src={p.avatar_url} alt="" className="h-10 w-10 shrink-0 rounded-full object-cover" />
                      ) : (
                        <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-muted text-muted-foreground">
                          <Scissors className="h-4 w-4" aria-hidden="true" />
                        </span>
                      )}
                      <span className="min-w-0">
                        <span className="block truncate font-medium">{p.nome}</span>
                        {p.especialidade && (
                          <span className="block truncate text-xs text-muted-foreground">{p.especialidade}</span>
                        )}
                      </span>
                    </button>
                  );
                })}
              </div>
            )}
          </section>
        )}

        {/* ---------------- Passo 3: dia e hora ---------------- */}
        {profissionalEfetivo && servicoIds.length > 0 && (
          <section>
            <h2 ref={passo === 'horario' ? destinoDoFoco : undefined} tabIndex={-1} className="mb-3 flex scroll-mt-20 items-center gap-2 text-sm font-medium text-muted-foreground">
              <Clock className="h-4 w-4" aria-hidden="true" /> 3. Quando
            </h2>
            <p className="mb-2 text-sm text-muted-foreground">Horários no fuso da barbearia ({fuso}).</p>

            <div className="flex gap-2 overflow-x-auto pb-2">
              {dias.map((d) => {
                const ativo = isSameDay(d, dia);
                return (
                  <button
                    key={d.toISOString()}
                    type="button"
                    aria-pressed={ativo}
                    onClick={() => {
                      setDia(d);
                      limparHorario();
                      setPasso('horario');
                    }}
                    className={`flex shrink-0 flex-col items-center rounded-lg border px-3 py-2 text-sm transition-colors ${
                      ativo ? 'border-primary font-medium' : 'hover:bg-muted/40'
                    }`}
                    style={ativo && cor ? { borderColor: cor } : undefined}
                  >
                    <span className="text-xs text-muted-foreground">
                      {format(d, 'EEE', { locale: ptBR })}
                    </span>
                    <span>{format(d, 'd/MM')}</span>
                  </button>
                );
              })}
            </div>

            <div className="mt-4">
              {!horario && detalhesDaOferta}
              {passo === 'horario' && aviso && <p className="mb-3 text-sm">{aviso}</p>}
              {ocupacao.isLoading || (horarioParaRevalidar !== null && !ocupacao.isError) ||
                (passo === 'horario' && !!aviso && ocupacao.isFetching) ? (
                <div>
                  <p role="status" className="mb-2 text-sm text-muted-foreground">Conferindo horários…</p>
                  <Skeleton className="h-24 w-full" />
                </div>
              ) : ocupacao.isError ? (
                <div className="space-y-3 rounded-lg border border-dashed p-6 text-center">
                  <p className="text-sm text-destructive">Não foi possível consultar os horários.</p>
                  <Button variant="outline" onClick={() => void ocupacao.refetch()}>Tentar de novo</Button>
                </div>
              ) : horarios.length === 0 ? (
                <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">
                  Sem horário livre neste dia para {duracaoTotal} minutos de atendimento.
                  Tente outro dia.
                </p>
              ) : (
                <div className="flex flex-wrap gap-2">
                  {horarios.map((h) => {
                    const ativo = !!horario && h.getTime() === horario.getTime();
                    return (
                      <button
                        key={h.toISOString()}
                        type="button"
                        aria-pressed={ativo}
                        onClick={() => {
                          limparHorario();
                          setHorario(h);
                          setOfertaExibida(ofertaAtual);
                          setPasso('confirmar');
                        }}
                        className={`rounded-md border px-3 py-2 text-sm tabular-nums transition-colors ${
                          ativo ? 'border-primary font-medium' : 'hover:bg-muted/40'
                        }`}
                        style={ativo && cor ? { borderColor: cor, backgroundColor: `${cor}20` } : undefined}
                      >
                        {format(h, 'HH:mm')}
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </section>
        )}

        {/* ---------------- Passos 4 e 5: login e confirmação ---------------- */}
        {horario && (
          <section className="rounded-xl border bg-card p-5">
            <h2 ref={passo === 'confirmar' ? destinoDoFoco : undefined} tabIndex={-1} className="mb-4 scroll-mt-20 text-sm font-medium text-muted-foreground">4. Confirmar</h2>
            {aviso && <p className="mb-3 text-sm">{aviso}</p>}
            {detalhesDaOferta}

            <dl className="space-y-1 text-sm">
              <div className="flex justify-between gap-4">
                <dt className="text-muted-foreground">Serviços</dt>
                <dd className="text-right">{servicosEscolhidos.map((s) => s.nome).join(' + ')}</dd>
              </div>
              <div className="flex justify-between gap-4">
                <dt className="text-muted-foreground">Quando</dt>
                <dd className="text-right">
                  {format(horario, "EEEE, d 'de' MMMM 'às' HH:mm", { locale: ptBR })}
                </dd>
              </div>
              <div className="flex justify-between gap-4">
                <dt className="text-muted-foreground">Duração</dt>
                <dd>{duracaoDoResumo} min</dd>
              </div>
              <div className="flex justify-between gap-4 pt-1 font-medium">
                <dt>Total</dt>
                <dd className="tabular-nums">{MOEDA.format(precoTotal)}</dd>
              </div>
            </dl>

            <div className="mt-4 space-y-2">
              <label htmlFor="obs" className="text-sm font-medium">
                Preferências (opcional)
              </label>
              <textarea
                id="obs"
                rows={2}
                maxLength={1000}
                value={observacoes}
                onChange={(e) => setObservacoes(e.target.value)}
                placeholder="Algo que o profissional precise saber."
                className="flex w-full rounded-md border border-input bg-transparent px-3 py-2 text-sm shadow-sm placeholder:text-muted-foreground focus-visible:outline-none focus-visible:ring-1 focus-visible:ring-ring"
              />
            </div>

            {user ? (
              <Button
                className="mt-4 w-full"
                disabled={enviando}
                style={cor ? { backgroundColor: cor, color: '#0a0a0a' } : undefined}
                onClick={() => void confirmar()}
              >
                {enviando ? 'Confirmando...' : mudancas.length > 0 ? 'Confirmar com as alterações' : 'Confirmar agendamento'}
              </Button>
            ) : (
              <div className="mt-4 space-y-3 rounded-md border border-border bg-muted/40 p-4">
                <p className="text-sm">
                  Entre na sua conta para continuar. Vamos conferir novamente se o horário está livre.
                </p>
                <div className="flex flex-wrap gap-2">
                  <Button size="sm" onClick={() => navigate('/login', {
                    state: {
                      reserva: {
                        slug, servicoIds, profissionalId: profissionalEfetivo,
                        horario: horario.getTime(), criadoEm: Date.now(),
                        oferta: ofertaDoResumo,
                      },
                    },
                  })}>
                    <LogIn className="mr-2 h-4 w-4" aria-hidden="true" />
                    Entrar
                  </Button>
                  <Button asChild size="sm" variant="outline">
                    <Link to="/cadastro">Criar conta</Link>
                  </Button>
                </div>
              </div>
            )}
          </section>
        )}

        {passo === 'servicos' && aviso && <p className="text-sm">{aviso}</p>}
        {veioDoRepetir && (
          <p className="text-center text-xs text-muted-foreground">
            <Badge variant="outline" className="mr-2">Repetir</Badge>
            Profissional carregado do seu último atendimento. Escolha os serviços e o horário.
          </p>
        )}

        {passo === 'servicos' && servicoIds.length === 0 && (
          <p className="text-center text-sm text-muted-foreground">
            Escolha ao menos um serviço para continuar.
          </p>
        )}
        </fieldset>
        {tentativaIncerta && (
          <section className="rounded-xl border bg-card p-5">
            <h2 className="font-medium">Confira se a reserva foi registrada</h2>
            <p role="status" className="mt-2 text-sm text-muted-foreground">
              {user?.id !== tentativaIncerta.usuarioId
                ? 'Entre com a mesma conta para acompanhar a reserva em Meus agendamentos.'
                : falhaNaVerificacao
                  ? 'Ainda não foi possível verificar a reserva. Tente de novo quando a conexão voltar.'
                  : 'A resposta não chegou. Vamos verificar a reserva antes de reenviar.'}
            </p>
            {user?.id === tentativaIncerta.usuarioId && (
              <Button className="mt-4 w-full" disabled={enviando} onClick={() => void confirmar()}>
                {enviando ? 'Verificando…' : 'Verificar e tentar de novo'}
              </Button>
            )}
          </section>
        )}
      </main>
    </div>
  );
}
