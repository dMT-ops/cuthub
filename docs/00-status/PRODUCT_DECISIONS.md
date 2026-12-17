# CutHub — decisões de produto

Este registro distingue o comportamento vigente, as recomendações para a próxima implementação e as escolhas ainda abertas. Consulte o [plano](PRODUCT_ROADMAP.md), a [matriz](FEATURE_MATRIX.md) e o [estado atual](PROJECT_STATUS.md).

## Decisões vigentes no produto

- **Suspender sem apagar vínculos.** O banco restringe o acesso privado da conta enquanto durar a suspensão. A agenda da loja e o histórico são preservados. A administração registra a suspensão e a reativação. [Regras por papel](../../README.md#permissões-e-suspensão-de-contas)

- **Separar pedido e confirmação.** A reserva pública nasce pendente. A confirmação muda o estado e gera o aviso correspondente. Na fase 15.1 validada localmente, os lembretes de comparecimento exigem confirmação. [Reserva pública](../../supabase/migrations/00019_promocoes_e_agendamento_publico.sql) · [Notificações](../../supabase/migrations/00032_vinculo_em_todas_e_alarme_do_cron.sql)
- **Usar o calendário da loja.** Agenda, reserva e conferência diária interpretam datas e horários no fuso cadastrado. Os indicadores globais têm referência de São Paulo. [Regras de data e hora](../../README.md#como-o-cuthub-interpreta-datas-e-horários)
- **Preservar o atendimento diante de conflito.** Hoje a gestão remarca reservas confirmadas. Quando a nova vaga é ocupada, o horário original é preservado. A fase 15.2 aplica a mesma garantia ao cliente titular de uma reserva futura pendente ou confirmada. Uma única operação altera a data e a hora, preservando duração, preço, serviços, profissional e status. [Fluxo atual](../../README.md#remarcar-um-atendimento)
- **Registrar recebimento com ação da gestão.** Concluir o serviço cria uma pendência para conferência. O lançamento financeiro é uma ação separada. [Atendimentos a lançar](../../src/components/financeiro/AtendimentosAReceber.tsx)

## Recomendações para implementação

| Tema | Recorte recomendado | Motivo | Evidência que mudaria o recorte |
|---|---|---|---|
| Autonomia da reserva | Detalhes e cancelamento primeiro, remarcação em seguida. Começar com reservas futuras pendentes ou confirmadas, mantendo o registro e validando a titularidade no servidor. | A fase 15.1 implementa e valida localmente o cancelamento no destino indicado pelo sino, reaproveitando a notificação da gestão. | Se o cliente não conseguir sequer criar ou recuperar a conta durante o teste da primeira reserva, antecipar essa correção. |
| Política de cancelamento | Na primeira versão, propor uma regra uniforme até o início do atendimento. Avisar qual é a regra antes da ação. Definir prazo, exceções e eventual cobrança em decisão própria. | Entrega o caminho essencial e permite observar onde a gestão precisa intervir. | Se cancelamentos de última hora inviabilizarem a rotina do piloto, antecipar o prazo por loja. |
| Publicação | Propor rascunho, publicado por link e listado no catálogo. Derivar prontidão dos dados efetivos, incluindo serviço, profissional, jornada e fuso. Revisar o acesso direto e a reserva pública juntos. | A loja pode entrar na vitrine vazia. Hoje a preferência de sair do catálogo também afeta a consulta pelo slug. | Se o piloto usar somente links diretos, entregar esse modo primeiro e adiar a listagem. |
| Agenda e caixa | Validar elegibilidade por profissional no servidor antes de oferecer especialidades. Registrar forma e data real de recebimento antes de expandir para comandas ou integrar pagamentos. | Evita oferecer serviço indisponível e melhora a conferência com os módulos existentes. | Antecipar a elegibilidade se a equipe tiver especialidades obrigatórias. Antecipar o recebimento se a gestão precisar da conferência para adotar o sistema. |
| Comunicação e recorrência | Usar o sino para a gestão da reserva e experimentar contato manual para oferta de vaga ou retorno. | Dá para observar a demanda antes de manter um provedor externo, permissões e tratamento de falhas de envio. | Se clientes perderem confirmações ou a equipe gastar tempo recorrente com mensagens manuais, reavaliar e-mail ou WhatsApp. |
| SaaS comercial | Separar situação operacional da loja e situação da assinatura. Propor preservação das reservas existentes durante a transição comercial. | Pagamento, pausa comercial e suspensão administrativa têm efeitos diferentes. O desenho original foi arquivado como rascunho. | Validar uso recorrente e intenção de pagar antes de escolher provedor, trial e limites. |

## Escolhas abertas

- **Publicação e operação.** Definir o que ocorre quando uma loja publicada perde a última jornada agendável. A regra deve contemplar reservas já feitas e diferenciar retirar da busca de pausar novas reservas.
- **Financeiro.** Definir em qual evento a comissão é fixada e como representar taxas históricas desconhecidas. Alinhar edição, estorno, data real e acesso antes de prometer fechamento formal.
- **Privacidade e suporte.** Definir responsável por receber solicitações, acesso e exportação autorizados, retenção e desligamento de uma loja antes de operar com dados reais.
- **Assinatura.** Definir duração da avaliação, exigência de cartão, tolerância por atraso e efeito dos limites nos agendamentos futuros. A [Fase 13](../10-fases/FASE-13_onboarding_e_assinatura.md) preserva as opções estudadas.
- **Interface.** A revisão de acessibilidade acompanha os fluxos tocados. A transição da capa e o redesign geral seguem como pendências de interface no [estado atual](PROJECT_STATUS.md).

## Referências de mercado

A comparação usou páginas de ajuda dos fornecedores e material comercial do Barbearia.app. As referências embasam hipóteses de produto. A ordem acima se apoia nas lacunas identificadas no CutHub.

- Autonomia do cliente, fila de espera e serviços por profissional. [Agenda do Booksy](https://support.booksy.com/hc/pt-br/categories/20621760155154-Calend%C3%A1rio-e-Agendamentos) · [Configuração de serviços](https://support.booksy.com/hc/pt-br/articles/21028092250258)
- Feriados, rodízio e fechamento de conta e caixa. [Agenda da Trinks](https://ajuda.trinks.com/conhe%C3%A7a-a-agenda-trinks) · [Financeiro da Trinks](https://ajuda.trinks.com/financeiro-e-vendas)
- Recorrência, bloqueios e exportação de clientes. [Agenda da Fresha](https://www.fresha.com/help-center/knowledge-base/calendar) · [Exportação de clientes](https://www.fresha.com/help-center/knowledge-base/clients/58-export-your-client-list)
- Link direto, cancelamento e reserva sem senha descritos em material comercial. [Barbearia.app](https://barbearia.app/funcionalidades/agendamento)
- Direitos dos titulares de dados no Brasil. [ANPD](https://www.gov.br/anpd/pt-br/assuntos/titular-de-dados/direito-dos-titulares)
