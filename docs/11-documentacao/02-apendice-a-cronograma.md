# Apêndice A - Cronograma de Atividades do Projeto

O desenvolvimento do CutHub, iniciado neste 4º semestre, foi conduzido em
fases de trabalho numeradas, cada uma fechada com critério objetivo de
qualidade (verificação de tipos, testes automatizados, lint e build de
produção). O quadro abaixo apresenta o cronograma das atividades registradas.

| Período | Fase / Atividade | Entregável / Evidência |
|---|---|---|
| 01–05/09/2026 | **Fase 0** - estrutura de navegação (menu lateral) | Navegação base do painel administrativo |
| 04–08/09/2026 | **Fase 1** - saneamento do banco de dados e camada de dados | Correção de divergências entre o modelo planejado e o banco real; camada de acesso a dados consolidada |
| 08–10/09/2026 | **Fase 3** - catálogo de serviços | Cadastro de serviços com upload de imagem |
| 10–12/09/2026 | **Fase 4** - agenda e disponibilidade | Cálculo de horários livres; bloqueio de conflitos |
| 12–15/09/2026 | **Fase 5** - módulo financeiro | Lançamentos, comissões, fechamento por forma de pagamento |
| 15/09/2026 | **Fase 6** - dashboard administrativo | Métricas de faturamento e atendimentos |
| 16/09/2026 | **Fase 7** - configurações gerais | Dados da barbearia, kill switch de suspensão |
| 17/09/2026 | **Fase 8** - ambiente reproduzível | Ambiente local via Docker/Supabase padronizado para toda a equipe |
| 18/09/2026 | **Fase 9** - aprovação de escala e desligamento de profissional | Fluxo de aprovação implementado e validado |
| 19/09/2026 (madrugada) | **Fase 10** - central de notificações in-app | Central no sino e lembretes automáticos no aplicativo |
| 19/09/2026 | **Fase 10.4** - limpeza técnica; escopo da Fase 11 (PWA) definido | PWA confirmado como já existente; recurso de favoritos identificado |
| 19/09/2026 | **Fase 12** - auditoria completa do projeto (7 módulos) | Relatório de auditoria; criação das rotinas de abertura/fechamento de sessão de trabalho |
| 19/09/2026 (fechamento) | Correção integral da auditoria: 2 bugs críticos, 3 de prioridade média, 8 itens de dívida técnica | `npm audit` sem vulnerabilidades; 72 testes automatizados passando |
| 21/09/2026 | Identidade visual - painel passa a refletir a marca de cada barbearia | Personalização de cor, logo e nome; 81 testes passando |
| 22/09/2026 | Correção de precisão na conversão de cor | Varredura de 1.264.152 combinações de cor; 84 testes passando |
| 22/09/2026 | **Fase 13.1** - fundação visual da porta de entrada (landing, login, cadastro) | Sistema de tokens de cor e tipografia; 93 testes passando |
| 22/09/2026 | **Fase 13.2** - validação do fluxo de jornada; correção de sobreposição de horário | Tela de pedidos de jornada; nova trava de banco de dados |
| 22/09/2026 | **Fase 13.3/13.4** - redesign da porta de entrada e correção de contraste | Landing page redesenhada e validada em múltiplas resoluções |
| 23/09/2026 | Ajustes de usabilidade na área do cliente | Reposicionamento do botão de agendar, aprovado pelo grupo |
| 23/09/2026 | **Fase 14.1** - profissional passa a registrar lançamentos no caixa | Nova regra de negócio implementada com restrição por categoria |
| 02–05/10/2026 | **Fase 14.2** — avisos e resumo da agenda | Vínculo entre avisos e agendamentos, resumo da agenda e monitoramento de tarefas agendadas |
| 09/12/2026 | Remarcação no painel e ajuste de contraste em Promoções | Validação com gerente em UTC, disputa de vaga e contraste nos dois temas. [PR #2](https://github.com/dMT-ops/cuthub/pull/2) e [PR #3](https://github.com/dMT-ops/cuthub/pull/3) |
| Dezembro/2026 | Continuidade da reserva pública e conferência financeira | Retomada após login, recuperação sem duplicar, revisão de oferta e conferência diária no fuso da barbearia. [Entregas e validações](../00-status/PROJECT_STATUS.md#entregas-recentes) |
| 10/12/2026 | Recuperação da consulta e fuso da Agenda diária | Validação local de falha e nova tentativa, seguida de conferência dos horários nos dois lados da meia-noite com o navegador em UTC e São Paulo. |

## Observações metodológicas

- Cada linha do quadro corresponde a uma sessão de trabalho fechada com
  critério de saída objetivo (verificação de tipos, suíte de testes, lint e
  build), o que atende à exigência da disciplina de que o cronograma mostre
  pontos de controle acompanháveis, e não apenas uma lista de tarefas.
- As atividades anteriores a 18/09/2026 (Fases 0 a 8) correspondem ao início
  da implementação, imediatamente após o encerramento da etapa de
  especificação nos semestres anteriores.
