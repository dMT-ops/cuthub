# CutHub — plano de produto

Base da revisão inicial: branch `feat/fase-implantacao`, commit `882d848` (PR #15). O [estado atual](PROJECT_STATUS.md) registra entregas e validações. A [matriz](FEATURE_MATRIX.md) mostra a cobertura por perfil. As [decisões de produto](PRODUCT_DECISIONS.md) explicam o escopo e o que pode mudar a ordem.

## Ordem de trabalho

| Ordem | Entrega | Resultado que permite avançar |
|---|---|---|
| 1 | **15.1 — Consultar e cancelar a própria reserva** | O cliente identifica o que reservou, libera a vaga ao cancelar e vê o cancelamento no histórico. A equipe identifica a alteração e outra conta consegue reservar a vaga liberada. |
| 2 | **15.2 — Remarcar a própria reserva** | O cliente troca para uma vaga válida em uma única operação. Se perder a disputa pelo novo horário, conserva o anterior. |
| 3 | **15.3.1 — Validação automática** | Cada PR verifica a aplicação e recria o banco local para executar as suítes SQL antes do piloto. |
| 4 | **15.3.2 — Disponibilidade e reserva** | Agenda, reserva e remarcação usam a mesma escala aprovada e respeitam o fechamento no fuso local. |
| 5 | **15.3.3 — Permissões e suspensão** | Restringir as operações por papel e loja e aplicar a suspensão mesmo com sessão aberta. |
| 6 | **16 — Primeira barbearia pronta para reservar** | O dono confirma o e-mail, retoma o cadastro, configura fuso, serviço, profissional e jornada, revisa o perfil e compartilha um link agendável. Recuperar a conta faz parte dessa entrega. |
| 7 | **17 — Agenda da equipe** | Balcão e reserva pública respeitam quais profissionais executam cada serviço. A equipe consegue acompanhar alterações feitas em outra sessão. Antecedência, fechamento geral e troca de profissional entram conforme o cenário do piloto. |
| 8 | **18 — Do atendimento ao caixa** | A gestão registra quanto recebeu, quando e por qual forma de pagamento, com vínculo ao atendimento e total correto na conferência diária. Depois vêm comissão histórica e correções rastreáveis. |
| 9 | **19 — Recorrência e ocupação** | Experimentar oferta manual de vagas canceladas e agendamento de retorno. Considerar lista automatizada, recorrência fixa e promoções aplicáveis quando houver demanda observada. |
| 9 | **20 — Operação comercial SaaS** | Definir plano, avaliação, cobrança, inadimplência e saída sem comprometer os atendimentos já agendados. Integrar cobrança quando houver sinais de uso recorrente e intenção de pagar. |

O recorte inicial é uma barbearia pequena com link próprio e gestão de balcão. Comanda completa, estoque ligado à venda, pagamento dividido, avaliações e app nativo seguem como extensões condicionadas ao uso. Para um piloto com dados reais, confirmar acesso e suporte, privacidade, recuperação de conta, isolamento entre lojas e situação das migrações no ambiente de destino. A situação de produção das migrações `00033` a `00040` segue sem verificação.

## Fase 15.1 — consultar e cancelar a própria reserva

Implementada no [PR #16](https://github.com/dMT-ops/cuthub/pull/16) e validada no Supabase local com a migração `00037`. A fase 15.2 amplia esse fluxo com a remarcação pelo cliente.

**Escopo.** Na seção **Meus agendamentos**, mostrar horário no fuso da loja, situação em português claro, profissional, serviços, valor registrado e duração da reserva. Diferenciar solicitação pendente de horário confirmado. Permitir que o cliente autenticado cancele sua reserva futura pendente ou confirmada, com confirmação explícita. O servidor valida titularidade, estado atual e horário. O cancelamento preserva o registro, libera a vaga e usa os avisos existentes conforme o destinatário. Ajustar nessa entrega os lembretes que indicam uma ação ou confirmação incompatível com o estado da reserva.

**Critérios de aceite no Supabase local, com dados fictícios.**

1. No celular, uma conta reserva, consulta o resumo, vê a confirmação após ação da gestão e cancela. A Agenda e o histórico refletem a mudança, o profissional vinculado recebe o aviso aplicável e uma segunda conta consegue reservar a vaga.
2. Uma conta diferente, inclusive de outra barbearia, só consulta e altera as próprias reservas. Reserva iniciada, concluída ou com horário passado fica fora do cancelamento pelo cliente. Conferir uma reserva perto da meia-noite com o navegador em outro fuso.
3. Duplo envio, queda de conexão após a gravação e corrida com atualização pela equipe deixam um estado coerente. Após recarregar, o cliente vê o resultado gravado e os avisos de cancelamento não se repetem por reenvio.

Remarcação pelo cliente, prazos configuráveis, cobrança, reembolso, WhatsApp e calendário externo ficam para entregas próprias. Se a inspeção encontrar dados históricos incompletos, exibir o que estiver registrado e sinalizar os campos indisponíveis.

## Fase 15.2 — remarcar a própria reserva

Implementada no [PR #17](https://github.com/dMT-ops/cuthub/pull/17) e validada no Supabase local com a migração `00038`.
Em **Meus agendamentos**, o titular pode trocar a data e a hora da sua reserva
futura pendente ou confirmada. O mesmo registro conserva profissional, serviços,
preço, duração e status. Se outra reserva ocupar a nova vaga, nenhuma alteração
é gravada e a grade é consultada de novo. O servidor também rejeita horários
fora da disponibilidade e alterações baseadas em uma versão anterior.

A troca de profissional, a mudança de serviços, as políticas comerciais
de remarcação e os pagamentos ficam em entregas próprias.

## Como acompanhar

- No teste local, registrar se cliente e equipe completam o fluxo sem instrução, se entendem pendente e confirmado e se identificam a vaga reaberta.
- No piloto, medir primeiro a linha de base de solicitações que viram reservas confirmadas, desistências e mudanças que exigem conversa fora do sistema. Registrar contagens agregadas, sem copiar dados pessoais para a documentação.
- Rever a ordem se criar ou recuperar a conta impedir a primeira reserva, ou se uma equipe piloto depender de especialidades ou fechamento de caixa para começar. Esses sinais antecipam as entregas correspondentes.
- Em cada PR de produto, atualizar a matriz quando a cobertura mudar, o plano quando mudar a sequência e o registro de decisões quando surgir uma regra ou escolha nova. Registrar a entrega e a validação no [estado atual](PROJECT_STATUS.md) após a integração.
