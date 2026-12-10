# CutHub — estado atual

- **Revisão documental:** 2026-12-09
- **Branch padrão:** `feat/fase-implantacao`
- **Revisão de código de referência:** [`1c2b0b4`](https://github.com/dMT-ops/cuthub/commit/1c2b0b4)

## Entregas recentes

- **Remarcação no painel.** Donos e gerentes podem escolher um novo horário disponível para um agendamento confirmado. O cálculo usa o fuso cadastrado na barbearia. Em caso de disputa por uma vaga, o painel avisa e preserva o horário anterior. [PR #2](https://github.com/dMT-ops/cuthub/pull/2)
- **Avisos de remarcação.** O aviso mais recente substitui o anterior. A implementação considera os destinatários vinculados ao atendimento e exclui quem realizou a alteração. A regra de produto sobre o número de avisos por destinatário ainda aguarda confirmação.
- **Contraste em Promoções.** O percentual foi medido em 14,46:1 no tema claro e 15,12:1 no escuro, acima da meta de 4,5:1 nos dois temas. [PR #3](https://github.com/dMT-ops/cuthub/pull/3)
- **Fase 14.** O caixa do profissional e os avisos no sino foram entregues. O banco local conta com 32 migrações, incluindo lembretes, resumo de agenda e monitoramento de tarefas agendadas.

## Evidência de validação

Na revisão local da branch padrão em `1c2b0b4`, passaram 125 testes em 17
arquivos e o build. O lint registrou 13 avisos e zero erros. No Chromium em
UTC, o gerente escolheu 11h em São Paulo, o banco gravou 14h UTC e o cliente
recebeu o aviso para 11h. Reservas concorrentes preservaram o horário
original. O percentual de Promoções foi medido novamente nos dois temas
nesse mesmo checkout. A verificação em produção está pendente.

## Pendências de produto e interface

- Ampliar a revisão de contraste além do selo de Promoções. As medições antigas de ocorrências de `text-primary` pertencem ao histórico e precisam ser refeitas antes de orientar a próxima rodada.
- Confirmar a regra de substituição dos avisos de remarcação por destinatário.
- Definir quando uma barbearia recém-criada pode aparecer no catálogo com perfil vazio.
- Decidir o comportamento da transição da capa entre o catálogo e o perfil, considerando a espera pelos dados e a tela de carregamento.
- Decidir o escopo do redesign e das animações do painel e do console administrativo.

Ocorrências do ambiente local e decisões de fases anteriores estão no [diário de desenvolvimento](../09-log/DEV_LOG.md). As instruções vigentes de instalação e validação estão no [README](../../README.md).
