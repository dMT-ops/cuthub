import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Skeleton } from '@/components/ui/skeleton';
import { useBarbeariaAtual } from '@/hooks/useBarbeariaAtual';
import { useAtendimentosAReceber, useLancamentos } from '@/hooks/useFinanceiro';
import { diaDaBarbearia, periodoDaConferencia } from '@/lib/conferencia-diaria';
import { AtendimentosAReceber } from './AtendimentosAReceber';
import { FechamentoPorPagamento } from './FechamentoPorPagamento';

export function ConferenciaDiaria({ barbeariaId }: { barbeariaId: string }) {
  const { barbearia, isLoading } = useBarbeariaAtual();
  const [diaSelecionado, setDiaSelecionado] = useState<string>();
  const fusoHorario = barbearia?.fuso_horario;
  const hoje = fusoHorario ? diaDaBarbearia(new Date(), fusoHorario) : null;
  const dia = diaSelecionado ?? hoje ?? '';
  const periodo = fusoHorario && hoje ? periodoDaConferencia(dia, fusoHorario) : null;
  const idDaConsulta = periodo ? barbeariaId : undefined;
  const pagamentos = useLancamentos(idDaConsulta, periodo ? {
    ...periodo, tipo: 'entrada', fimExclusivo: true,
  } : undefined);
  const pendencias = useAtendimentosAReceber(idDaConsulta, periodo?.inicio, periodo?.fim, true);

  return (
    <section aria-labelledby="titulo-conferencia-diaria" className="space-y-4 rounded-xl border bg-card p-4">
      <h2 id="titulo-conferencia-diaria" className="text-lg font-semibold">Conferência diária</h2>
      {!fusoHorario || !hoje ? (
        isLoading ? <Skeleton className="h-24 w-full" /> : (
          <p role="alert" className="text-sm text-destructive">Não foi possível identificar o fuso da barbearia.</p>
        )
      ) : (
        <>
          <div className="flex flex-wrap items-end gap-3">
            <div className="space-y-1">
              <Label htmlFor="dia-da-conferencia">Dia da conferência</Label>
              <Input
                id="dia-da-conferencia"
                type="date"
                value={dia}
                onChange={(event) => setDiaSelecionado(event.target.value)}
              />
            </div>
            <Button type="button" variant="outline" onClick={() => setDiaSelecionado(undefined)}>Hoje</Button>
          </div>
          <p className="text-sm text-muted-foreground">
            Fuso da barbearia ({fusoHorario}). A lista considera a data do atendimento.
          </p>
          {periodo ? (
            <div className="grid items-start gap-4 xl:grid-cols-2">
              {pagamentos.isError ? (
                <div className="space-y-3 rounded-lg border p-4">
                  <p role="alert" className="text-sm">Não foi possível consultar as entradas do dia.</p>
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    disabled={pagamentos.isFetching}
                    onClick={() => void pagamentos.refetch()}
                  >
                    {pagamentos.isFetching ? 'Conferindo…' : 'Tentar de novo'}
                  </Button>
                </div>
              ) : (
                <FechamentoPorPagamento
                  diario
                  lancamentos={pagamentos.data ?? []}
                  isLoading={pagamentos.isPending}
                />
              )}
              <AtendimentosAReceber
                somenteLeitura
                fusoHorario={fusoHorario}
                periodo={periodo}
                atendimentos={pendencias.atendimentos}
                isPending={pendencias.isPending}
                isFetching={pendencias.isFetching}
                isError={pendencias.isError}
                onRetry={() => void pendencias.refetch()}
              />
            </div>
          ) : (
            <p className="text-sm text-muted-foreground">Escolha um dia válido para conferir.</p>
          )}
        </>
      )}
    </section>
  );
}
