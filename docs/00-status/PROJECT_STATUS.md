# CutHub — estado atual

- **Revisão documental:** 2026-12-09
- **Branch padrão:** `feat/fase-implantacao`
- **Revisão de código de referência:** [`f8ba085`](https://github.com/dMT-ops/cuthub/commit/f8ba08555de3c4bac391077cd8c45cb2c0f169a7)

## Entregas recentes

- **Remarcação no painel.** Donos e gerentes podem escolher um novo horário disponível para um agendamento confirmado. O cálculo usa o fuso cadastrado na barbearia. Em caso de disputa por uma vaga, o painel avisa e preserva o horário anterior. [PR #2](https://github.com/dMT-ops/cuthub/pull/2)
- **Avisos de remarcação.** Quando cliente e profissional têm contas distintas, cada um recebe o novo horário no sino. Quem remarca fica sem aviso desse atendimento, inclusive se tiver recebido a remarcação anterior. Se uma única conta ocupa os dois papéis no mesmo atendimento e outra pessoa remarca, ela recebe um único aviso que abre **Meus agendamentos**. Essa regra foi validada no preview com a migração `00033`.
- **Contraste em Promoções.** O percentual foi medido em 14,46:1 no tema claro e 15,12:1 no escuro, acima da meta de 4,5:1 nos dois temas. [PR #3](https://github.com/dMT-ops/cuthub/pull/3)
- **Fase 14.** O caixa do profissional e os avisos no sino foram entregues. As migrações de lembretes, resumo de agenda e monitoramento de tarefas agendadas foram validadas localmente.

## Evidência de validação

A revisão de preço e duração foi validada no Chromium com emulação de iPhone e
Supabase local. Quando a nova duração ainda cabia, a reserva só foi gravada
após o novo aceite. Quando deixou de caber, a tela voltou à grade mantendo os
serviços selecionados. Passaram 141 testes da aplicação, seis verificações
SQL dessa revisão e o build.

## Situação da revisão de preço e duração

A migração `00035` foi aplicada no Supabase local. A situação das migrações
`00033` a `00035` em produção permanece sem verificação.

## Validações anteriores

A **Conferência diária** do Financeiro foi validada no Chromium em UTC com o
Supabase local e uma barbearia no fuso de São Paulo. Foram conferidos o último
microssegundo do dia e a virada da meia-noite, as entradas sem forma de
pagamento, os atendimentos com receita registrada em outro dia e a
recuperação de uma falha simulada. A visão diária ficou oculta para o perfil
profissional. Passaram 139 testes, incluindo dias de 23 e 25 horas, e o build.
Essa entrega usa as consultas existentes e dispensa migração.

A recuperação da reserva sem resposta foi validada no Chromium e no Supabase
local com a migração `00034`. A interface consultou a tentativa antes de
reenviar quando a conexão caiu antes da gravação. Quando a resposta se perdeu
depois da gravação, a consulta encontrou a reserva existente. Dois envios
simultâneos com a mesma chave retornaram o mesmo ID. A suíte SQL também
verificou que outra conta não consegue consultar a tentativa.

No Financeiro, o Chromium com o Supabase local confirmou que uma falha
simulada na consulta de atendimentos exibe um aviso com **Tentar de novo**.
O aviso reaparece se a falha persistir. Quando a consulta volta a responder,
o bloco mostra os atendimentos pendentes ou informa que todos foram lançados,
conforme os dados do período.

Na retomada da reserva pública, o cliente volta à mesma barbearia depois de
entrar com uma conta existente. A tela restaura
serviços, profissional e dia e consulta a disponibilidade antes de recuperar
o horário. O fluxo foi validado com dados fictícios no Supabase local e no
Chromium com emulação de iPhone 13, toque, viewport de 390 px e fuso de São
Paulo. Passaram os cenários de vaga livre após recarregar o login, vaga
ocupada durante o login e vaga ocupada no envio. Nos dois conflitos, foi
possível selecionar outra hora e encontrar a solicitação em **Meus
agendamentos**. Os 135 testes e o build passaram.

Em `f8ba085`, passaram 125 testes da aplicação, quatro verificações SQL e o build. O lint registrou 13 avisos e zero erros. No Chromium, o aviso único abriu a reserva atualizada. Os três percentuais da Agenda e os controles de data da Agenda e do Financeiro atingiram pelo menos 4,70:1 nos dois temas. A navegação por teclado na Agenda também passou.

Na revisão local da branch padrão em `1c2b0b4`, passaram 125 testes em 17
arquivos e o build. O lint registrou 13 avisos e zero erros. No Chromium em
UTC, o gerente escolheu 11h em São Paulo, o banco gravou 14h UTC e o cliente
recebeu o aviso para 11h. Reservas concorrentes preservaram o horário
original. O percentual de Promoções foi medido novamente nos dois temas
nesse mesmo checkout. A verificação em produção está pendente.

## Pendências de produto e interface

- Continuar a revisão de contraste nas demais telas. Já foram medidos nos dois temas o selo de Promoções, os três percentuais da Agenda e os controles de data da Agenda e do Financeiro.
- Definir quando uma barbearia recém-criada pode aparecer no catálogo com perfil vazio.
- Decidir o comportamento da transição da capa entre o catálogo e o perfil, considerando a espera pelos dados e a tela de carregamento.
- Decidir o escopo do redesign e das animações do painel e do console administrativo.

Ocorrências do ambiente local e decisões de fases anteriores estão no [diário de desenvolvimento](../09-log/DEV_LOG.md). As instruções vigentes de instalação e validação estão no [README](../../README.md).
