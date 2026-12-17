# CutHub — estado atual

- **Revisão documental:** 2026-12-17
- **Branch padrão:** `feat/fase-implantacao`
- **Revisão de código de referência:** [`ef85c4c`](https://github.com/dMT-ops/cuthub/commit/ef85c4c7fd9719d0de1fc164523a2a6e53f2897e)

## Fase 15.3.3 — permissões e suspensão de contas

A [00040](../../supabase/migrations/00040_permissoes_contas_suspensas.sql)
restringe a gestão de acessos, os cadastros vinculados e o uso de dados
privados por contas suspensas. As políticas restritivas complementam as
permissões por loja. O aviso de suspensão usa a leitura do próprio perfil.
A [matriz de acesso](../../README.md#permissões-e-suspensão-de-contas)
descreve o comportamento esperado por papel.

A validação local incluiu 36 novos testes SQL em duas barbearias, com
101 verificações SQL no total. No Chromium móvel em UTC, uma conta fictícia
já conectada viu o bloqueio ao recuperar o foco, continuou bloqueada após
recarregar e recuperou a área do cliente na mesma sessão após reativação.
Os dados de teste foram removidos. Passaram 150 testes da aplicação e o
build. O lint manteve 13 avisos.

## Fase 15.3.2 — disponibilidade e reserva

A [00039](../../supabase/migrations/00039_disponibilidade_unificada.sql)
centraliza as vagas em `reserva_privada.vagas`. A grade pública usa
`horarios_para_reservar`, a Agenda usa `horarios_do_balcao` e a remarcação do
cliente continua usando `horarios_para_remarcar`. O balcão revalida inserções
e mudanças de horário pelo papel autenticado. A restrição de sobreposição
continua decidindo disputas de gravação. A autoria do cancelamento no balcão continua pendente.

No Supabase local, 65 testes SQL passaram. A nova suíte cobre 18 casos.
Duas confirmações concorrentes para a mesma vaga produziram uma reserva
e um conflito 23P01. No Chromium em UTC, validamos a criação pelo balcão
em Manaus, a retomada com disputa no login e no envio e a revisão de oferta
com e sem espaço para a nova duração. Passaram 147 testes da aplicação e o
build. O lint registrou 13 avisos.

## Fase 15.3.1 — validação automática

O [workflow de integração contínua](../../.github/workflows/ci.yml) separa
a validação da aplicação e os testes do banco em dois jobs. A configuração
e a reprodução local estão no [README](../../README.md#integração-contínua).
As reservas fictícias das quatro suítes que consultam disponibilidade usam
uma data 14 dias à frente para evitar o feriado geral da migração 00008.
A validação local passou com 147 testes da aplicação e 47 testes SQL.
O lint registrou 13 avisos e o build passou. A CI não altera produção.

## Alinhamento de fusos

O [PR #14](https://github.com/dMT-ops/cuthub/pull/14) reúne o alinhamento de fusos. A migração `00036` fornece o fuso no catálogo, nas promoções e nas reservas do cliente. A Agenda semanal, mensal e anual usa o mesmo cálculo de limites das visões diárias. A revisão inclui também o balcão, as folgas, o Dashboard, os históricos, as promoções e o Financeiro. [Regras de data e hora](../../README.md#como-o-cuthub-interpreta-datas-e-horários)

No Chromium em UTC e Manaus, a Agenda separou domingo, 31/12/2028 às 23h30, de segunda, 01/01/2029 às 00h30, nas viradas de semana, mês e ano. No navegador em UTC também foram validadas a revisão da oferta na reserva pública e a conferência diária do caixa com dados fictícios.

Na revisão do PR, as seis visões da Agenda, a reserva pública e a conferência diária foram verificadas novamente com o Supabase local na `00036`. Passaram 147 testes da aplicação, 17 testes SQL e o build. O lint registrou 13 avisos e zero erros. A rodada complementar no Chromium em UTC usou uma barbearia em Manaus. Foram verificados o próximo atendimento no Dashboard e seu atalho, a criação no balcão, as folgas e o painel de aprovação, os históricos de clientes e profissionais, as reservas e promoções na área do cliente, a mudança de competência no Financeiro, a edição de lançamentos, as comissões e as despesas recorrentes. Na reserva pública em Manaus, a retomada após login preservou as escolhas e recuperou conflitos de horário durante o login e no envio. O console administrativo foi conferido com a referência de São Paulo na auditoria e no indicador mensal.

A edição de promoções passou a preservar a vigência já gravada quando os campos de início e fim mantêm os horários exibidos. O teste reproduziu a perda de segundos e microssegundos ao editar apenas a descrição e confirmou que a correção preserva o instante original. A revisão do [PR #15](https://github.com/dMT-ops/cuthub/pull/15) confirmou no Chromium em UTC, com Supabase local na migração `00036`, que editar só a descrição preserva os segundos e microssegundos de início e término de uma promoção em Manaus.

## Consulta de reservas na área do cliente

**Minha conta** e **Meus agendamentos** compartilham os rótulos de situação
e a recuperação de falhas com **Tentar de novo**. Os destaques **Hoje** e
**Amanhã** usam o fuso da barbearia nas próximas reservas. A tela recalcula
o dia e a divisão entre reservas futuras e histórico a cada 30 segundos e
ao recuperar o foco, sem nova consulta periódica.

No Chromium com tela móvel em UTC e Supabase local na `00038`, uma falha
simulada na consulta de **Meus agendamentos** exibiu o botão. Após remover
a falha, o clique recuperou a lista. Às 23h10 em Manaus, a reserva das
23h30 indicava **Hoje** e a das 00h30, **Amanhã**. Às 00h05, ao retomar o
foco, a segunda passou a indicar **Hoje**. Sem migração adicional.

## Fase 15.2 — remarcação da própria reserva

A migração `00038` permite remarcar uma reserva futura pendente ou
confirmada em **Meus agendamentos**. A grade usa a jornada e os bloqueios
aprovados, considerando a duração registrada e o fuso da loja. A troca
atualiza a reserva em uma única operação. Se a nova vaga for ocupada, o
horário original e os demais dados são preservados.

No Supabase local, uma segunda conta ocupou a vaga após a consulta e a
remarcação foi rejeitada. No Chromium em UTC, com emulação de iPhone e
uma reserva fictícia das 23h30 em Manaus, a tela informou o conflito,
atualizou as opções e permitiu escolher outra vaga. Após simular perda da
resposta da remarcação bem-sucedida, o reenvio confirmou o mesmo resultado
sem duplicar o aviso. Os dados fictícios foram removidos. Passaram 147 testes
da aplicação, 47 verificações SQL e o build. O lint manteve 13 avisos e zero
erros. Na revisão do [PR #17](https://github.com/dMT-ops/cuthub/pull/17), os 47
testes SQL e o cenário móvel foram repetidos com a `00038`. A situação da
migração em produção permanece sem verificação.

## Fase 15.1 — detalhes e cancelamento da própria reserva

A migração `00037` adiciona os serviços e preços registrados à consulta do
titular. O cliente pode cancelar uma reserva futura pendente ou confirmada.
A operação conserva o registro, libera a vaga e evita duplicar o aviso em
reenvios. A Agenda rejeita uma mudança de status baseada no estado anterior
ao cancelamento. Os lembretes de comparecimento usam apenas reservas confirmadas.

No Chromium com emulação de iPhone e navegador em UTC, uma reserva fictícia
das 23h30 em Manaus exibiu o horário, os serviços e o valor registrado.
Simulamos a perda da resposta após a gravação. O reenvio retornou sucesso,
o aviso ao profissional não duplicou e o cancelamento permaneceu no histórico
após recarregar. A suíte SQL com Supabase local confirmou a reocupação da vaga
por outra conta e a proteção de titularidade. Os dados de teste foram removidos.
Na revisão do [PR #16](https://github.com/dMT-ops/cuthub/pull/16), o fluxo móvel
e as suítes foram executados novamente. Passaram 147 testes da aplicação,
32 testes SQL e o build. A migração `00037` foi aplicada apenas no ambiente local.

## Entregas recentes

- **Recuperação do fuso da Agenda.** Quando a consulta inicial da barbearia falha, **Tentar de novo** recupera o fuso cadastrado e mantém a data, a visualização e os filtros. A validação local em Chromium UTC confirmou a recuperação de um atendimento às 23h30 no dia correto em Manaus.

- **Fuso da Agenda diária.** Dia, Lista e Kanban consultam o intervalo entre a meia-noite da data selecionada (inclusive) e a meia-noite seguinte (exclusive), no fuso cadastrado. A Agenda e a Conferência diária compartilham o cálculo em `src/lib/dia-da-barbearia.ts`. A alteração dispensa migração.

- **Recuperação da Agenda.** A consulta do período oferece **Tentar de novo** após uma falha e preserva a visualização e os filtros. Os totais ficam ocultos enquanto os dados estiverem indisponíveis. A mudança dispensa migração. [Guia da Agenda](../../README.md#recarregar-a-agenda-após-uma-falha)
- **Revisão da reserva pública.** Preço ou duração alterados pedem novo aceite. Quando o horário deixa de comportar o atendimento, a tela volta à grade com os serviços selecionados. [PR #10](https://github.com/dMT-ops/cuthub/pull/10)
- **Conferência diária.** A gestão confere entradas por forma de pagamento e atendimentos a lançar no fuso da barbearia. A data do lançamento e a do atendimento determinam suas respectivas listas. [PR #9](https://github.com/dMT-ops/cuthub/pull/9)
- **Recuperação de reserva.** Se a confirmação ficar sem resposta, o CutHub consulta a tentativa antes de reenviá-la com a mesma chave. [PR #8](https://github.com/dMT-ops/cuthub/pull/8)
- **Recuperação do Financeiro.** O erro na consulta de pendências oferece **Tentar de novo**. A mensagem de que todos estão lançados depende de uma consulta bem-sucedida. [PR #7](https://github.com/dMT-ops/cuthub/pull/7)
- **Retomada após login.** A reserva mantém as escolhas na mesma aba e confere a vaga novamente antes da confirmação. [PR #6](https://github.com/dMT-ops/cuthub/pull/6)

- **Remarcação no painel.** Donos e gerentes podem escolher um novo horário disponível para um agendamento confirmado. O cálculo usa o fuso cadastrado na barbearia. Em caso de disputa por uma vaga, o painel avisa e preserva o horário anterior. [PR #2](https://github.com/dMT-ops/cuthub/pull/2)
- **Avisos de remarcação.** Quando cliente e profissional têm contas distintas, cada um recebe o novo horário no sino. Quem remarca fica sem aviso desse atendimento, inclusive se tiver recebido a remarcação anterior. Se uma única conta ocupa os dois papéis no mesmo atendimento e outra pessoa remarca, ela recebe um único aviso que abre **Meus agendamentos**. Essa regra foi validada no preview com a migração `00033`.
- **Contraste em Promoções.** O percentual foi medido em 14,46:1 no tema claro e 15,12:1 no escuro, acima da meta de 4,5:1 nos dois temas. [PR #3](https://github.com/dMT-ops/cuthub/pull/3)
- **Fase 14.** O caixa do profissional e os avisos no sino foram entregues. As migrações de lembretes, resumo de agenda e monitoramento de tarefas agendadas foram validadas localmente.

## Evidência de validação

No Chromium, com o Supabase local e uma barbearia em `America/Sao_Paulo`, dois atendimentos fictícios às 23h30 e 00h30 apareceram uma vez cada, em dias consecutivos nas três visões. O teste foi repetido com o navegador em UTC e em São Paulo. O botão **Hoje** selecionou a data correta dos dois lados da meia-noite. Os dados fictícios foram removidos.

No Chromium com o Supabase local, a Agenda exibiu o aviso quando a consulta falhou e novamente quando a primeira tentativa repetiu a falha. Após restabelecer a consulta, a tela manteve o período, a visualização em lista e a busca. O agendamento fictício apareceu ao limpar a busca e foi removido após a validação. Passaram os 141 testes da aplicação e o build.

A revisão de preço e duração foi validada no Chromium com emulação de iPhone e
Supabase local. Quando a nova duração ainda cabia, a reserva só foi gravada
após o novo aceite. Quando deixou de caber, a tela voltou à grade mantendo os
serviços selecionados. Passaram 141 testes da aplicação, seis verificações
SQL dessa revisão e o build.

## Ponto de pausa e publicação

O ambiente de desenvolvimento local está na migração `00040`. A situação
das migrações `00033` a `00040` em produção permanece sem verificação. Ao retomar
a publicação, confira o histórico do banco de destino e aplique as migrações
pendentes em ordem. O frontend da reserva pública depende das funções
introduzidas em `00034` e `00035` e das visões da `00036`. A consulta dos
detalhes e o cancelamento da própria reserva dependem da `00037`. A
remarcação pelo cliente depende da `00038`. As grades pública e do balcão exigem a `00039`. A proteção de contas suspensas depende da `00040`. Consulte a [validação local](../../README.md#validação)
para repetir os testes antes de publicar.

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

O [plano de produto](PRODUCT_ROADMAP.md) registra os detalhes e o cancelamento da própria reserva como fase 15.1 e a remarcação pelo cliente como fase 15.2. Consulte a [matriz de funcionalidades](FEATURE_MATRIX.md) para lacunas por perfil e as [decisões de produto](PRODUCT_DECISIONS.md) para o escopo e as escolhas abertas.

- Continuar a revisão de contraste nas demais telas. Já foram medidos nos dois temas o selo de Promoções, os três percentuais da Agenda e os controles de data da Agenda e do Financeiro.
- Definir quando uma barbearia recém-criada pode aparecer no catálogo com perfil vazio.
- Decidir o comportamento da transição da capa entre o catálogo e o perfil, considerando a espera pelos dados e a tela de carregamento.
- Decidir o escopo do redesign e das animações do painel e do console administrativo.

Ocorrências do ambiente local e decisões de fases anteriores estão no [diário de desenvolvimento](../09-log/DEV_LOG.md). As instruções vigentes de instalação e validação estão no [README](../../README.md).
