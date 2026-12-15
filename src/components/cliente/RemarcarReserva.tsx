import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { TZDate } from '@date-fns/tz';
import { format } from 'date-fns';
import { toast } from 'sonner';
import { Button } from '@/components/ui/button';
import {
  Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle, DialogTrigger,
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { supabase } from '@/lib/supabase';

interface Props {
  id: string;
  inicio: string;
  horario: string;
  fusoHorario: string;
  aoRemarcar: () => void;
}

export function RemarcarReserva({ id, inicio, horario, fusoHorario, aoRemarcar }: Props) {
  const queryClient = useQueryClient();
  const [hoje, setHoje] = useState(() => format(new TZDate(Date.now(), fusoHorario), 'yyyy-MM-dd'));
  const diaOriginal = format(new TZDate(inicio, fusoHorario), 'yyyy-MM-dd');
  const [aberto, setAberto] = useState(false);
  const [dia, setDia] = useState(diaOriginal);
  const [novoInicio, setNovoInicio] = useState('');
  const [aviso, setAviso] = useState('');
  const dataValida = dia.length === 10 && dia >= hoje;

  const vagas = useQuery({
    queryKey: ['horarios_para_remarcar', id, dia],
    enabled: aberto && dataValida,
    staleTime: 0,
    queryFn: async () => {
      const { data, error } = await supabase.rpc('horarios_para_remarcar', {
        p_agendamento_id: id,
        p_dia: dia,
      }).abortSignal(AbortSignal.timeout(15_000));
      if (error) throw new Error('Não foi possível consultar os horários.');
      return data ?? [];
    },
  });

  const remarcacao = useMutation({
    mutationFn: async (destino: string) => {
      const { error, status } = await supabase.rpc('remarcar_agendamento_do_cliente', {
        p_agendamento_id: id,
        p_inicio_esperado: inicio,
        p_novo_inicio: destino,
      }).abortSignal(AbortSignal.timeout(15_000));
      if (error) {
        if (error.code === 'PT409') {
          setNovoInicio('');
          setAviso(error.message);
          void vagas.refetch();
        } else if (error.code === 'PT404' || error.code === 'PT422' || error.code === '42501') {
          setNovoInicio('');
          setAviso(error.message);
          void queryClient.invalidateQueries({ queryKey: ['meus_agendamentos'] });
          void vagas.refetch();
        } else {
          setAviso(status === 0 || status >= 500
            ? 'Não foi possível confirmar a remarcação. Tente novamente para conferir o resultado.'
            : 'Não foi possível remarcar. Tente novamente.');
        }
        return;
      }

      setAberto(false);
      toast.success('Agendamento remarcado.');
      aoRemarcar();
    },
  });
  const salvando = remarcacao.isPending;

  return (
    <Dialog open={aberto} onOpenChange={(abrir) => {
      if (salvando) return;
      if (abrir) {
        const diaAtual = format(new TZDate(Date.now(), fusoHorario), 'yyyy-MM-dd');
        setHoje(diaAtual);
        setDia(diaOriginal < diaAtual ? diaAtual : diaOriginal);
        setNovoInicio('');
        setAviso('');
      }
      setAberto(abrir);
    }}>
      <DialogTrigger asChild>
        <Button variant="outline" size="sm">Remarcar</Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Remarcar agendamento</DialogTitle>
          <DialogDescription>
            Horário atual: {horario}. Escolha outro horário com o mesmo profissional.
          </DialogDescription>
        </DialogHeader>
        <form className="space-y-4" onSubmit={(evento) => {
          evento.preventDefault();
          if (!novoInicio || salvando || vagas.isFetching) return;
          setAviso('');
          remarcacao.mutate(novoInicio);
        }}>
          <label className="block space-y-1 text-sm">
            <span>Nova data</span>
            <Input type="date" required min={hoje} value={dia} disabled={salvando} onChange={(evento) => {
              setDia(evento.target.value);
              setNovoInicio('');
              setAviso('');
            }} />
          </label>
          <label className="block space-y-1 text-sm">
            <span>Novo horário</span>
            <select
              className="block w-full rounded-md border bg-background p-2"
              value={novoInicio}
              required
              disabled={salvando || vagas.isFetching || vagas.isError || !vagas.data?.length}
              onChange={(evento) => { setNovoInicio(evento.target.value); setAviso(''); }}
            >
              <option value="">Escolha um horário</option>
              {vagas.data?.map((vaga) => (
                <option key={vaga} value={vaga}>{format(new TZDate(vaga, fusoHorario), 'HH:mm')}</option>
              ))}
            </select>
          </label>
          <p className="text-sm text-muted-foreground">Horários no fuso da barbearia.</p>
          {aviso && <p role="alert" className="text-sm text-destructive">{aviso}</p>}
          {vagas.isFetching ? <p role="status" className="text-sm">Consultando horários…</p>
            : vagas.isError ? (
              <div className="space-y-2">
                <p role="alert" className="text-sm">Não foi possível consultar os horários.</p>
                <Button type="button" variant="outline" size="sm" onClick={() => void vagas.refetch()}>
                  Tentar de novo
                </Button>
              </div>
            ) : dataValida && !vagas.data?.length ? <p className="text-sm">Nenhum horário disponível neste dia.</p> : null}
          <DialogFooter>
            <Button type="button" variant="outline" disabled={salvando} onClick={() => setAberto(false)}>Voltar</Button>
            <Button type="submit" disabled={salvando || vagas.isFetching || vagas.isError || !novoInicio}>
              {salvando ? 'Remarcando…' : 'Confirmar remarcação'}
            </Button>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
