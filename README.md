# CutHub

O CutHub é uma aplicação de agendamento e gestão para barbearias. O frontend usa React, TypeScript, Vite, Tailwind e shadcn/ui. O Supabase fornece autenticação, PostgreSQL, armazenamento e funções de banco. O frontend acessa esses serviços pelo cliente Supabase, com políticas de acesso por linha (RLS).

## Áreas do produto

| Área | Caminho | Funcionalidades |
|---|---|---|
| Pública | `/barbearias`, `/b/:slug` | Catálogo, perfil da barbearia e seleção de serviços, profissional e horário. A confirmação do agendamento exige login. |
| Cliente | `/minha-conta` | Agendamentos, favoritos, promoções e notificações no sino. |
| Gestão | `/dashboard` | Agenda, clientes, equipe, serviços, produtos, promoções, financeiro e configurações, conforme o papel. |
| Administração | `/admin` | Console da plataforma para o perfil `admin_supremo`. |

A ficha `cliente` pertence à barbearia e pode ser vinculada a uma conta por `usuario_id`. As políticas de acesso consideram a barbearia, o papel e o vínculo do usuário, conforme a operação.

### Retomar uma reserva depois de entrar

Na página de agendamento da barbearia, escolha os serviços, o profissional, o dia e o horário. Se estiver sem sessão, clique em **Entrar** no resumo e use uma conta existente. O CutHub volta à reserva na mesma aba e confere se a vaga continua livre antes de permitir o envio.

Se alguém ocupar a vaga durante o login ou antes do envio, a tela volta à escolha de horários e mantém os serviços, o profissional e o dia. Escolha outra hora e envie a solicitação para acompanhá-la em **Meus agendamentos**.

A retomada pelo login expira em 30 minutos. Preencha as preferências em texto livre após entrar. A criação de conta e a retomada em outro dispositivo ficam fora desse fluxo.

### Revisar alterações no preço ou na duração

Ao confirmar uma reserva, o CutHub confere o preço e a duração de cada serviço. Se houver mudança, a tela mostra os valores anteriores e os novos. Se o horário continuar disponível para a nova duração, clique em **Confirmar com as alterações**. Se o atendimento já não couber, a tela volta à grade com os serviços selecionados para você escolher outra hora antes de confirmar.

### Recuperar uma confirmação sem resposta

Se a confirmação da reserva ficar sem resposta, mantenha a tela aberta e clique em **Verificar e tentar de novo** quando a conexão voltar. Se a reserva já foi registrada, o CutHub abre **Meus agendamentos**. Se a consulta não encontrar a tentativa, o CutHub reenvia a mesma solicitação com o mesmo identificador. Se a consulta falhar, o botão permanece disponível para uma nova verificação.

Se você já fechou ou recarregou a página, confira **Meus agendamentos** antes de fazer outra reserva. A tela mantém o identificador da tentativa em memória enquanto está aberta.

### Consultar e cancelar a própria reserva

**Minha conta** e **Meus agendamentos** mostram a situação da reserva em
português. Os destaques **Hoje** e **Amanhã** seguem o fuso de cada barbearia.
Se a consulta falhar, use **Tentar de novo** para recarregar as reservas.
Se estiver sem conexão, aguarde a reconexão.

Em **Meus agendamentos**, abra **Ver detalhes** para consultar os serviços, o
valor registrado e a duração reservada. Cada horário aparece no fuso da
barbearia. **Aguardando confirmação** indica que a barbearia ainda precisa
confirmar o pedido.

Para desistir de uma reserva futura pendente ou confirmada, clique em
**Cancelar agendamento** e revise o horário antes de confirmar. O cancelamento
libera a vaga, mantém a reserva no **Histórico** e avisa o profissional com
conta vinculada, conforme as regras do sino. Se a resposta se perder, use
**Tentar de novo**. Um cancelamento já gravado continua valendo e o reenvio
dispensa outro aviso.

### Remarcar a própria reserva

Em **Meus agendamentos**, clique em **Remarcar** numa reserva futura pendente
ou confirmada. Escolha a nova data e hora no fuso da barbearia e confirme.
A remarcação mantém o profissional, os serviços, o preço, a duração e o
status. Uma solicitação pendente continua aguardando a confirmação da loja.

Se a vaga for ocupada antes da confirmação, o CutHub mantém o horário
original e atualiza as opções para que você escolha outra vaga. Se a resposta
se perder, confirme novamente o mesmo horário. Quando a troca já tiver sido
gravada, o reenvio confirma o resultado sem disparar outro aviso.

### Consultar o dia da barbearia

Nas visões **Dia**, **Lista**, **Kanban**, **Semana**, **Mês** e **Ano**, cada atendimento aparece na data e no horário de início no fuso cadastrado da barbearia. Para voltar ao dia atual da barbearia, clique na data entre as setas da Agenda (**Hoje**).

Por exemplo, em uma barbearia de São Paulo, um atendimento às 23h30 de terça aparece na terça, mesmo que o navegador em UTC já marque quarta-feira. Ao avançar um dia, você encontra o atendimento das 00h30 de quarta.

A semana começa na segunda-feira. Em Manaus, um atendimento às 23h30 de domingo entra na semana que termina, mesmo quando em UTC já é segunda-feira. O horário de 00h30 de segunda pertence à semana seguinte.

### Como o CutHub interpreta datas e horários

- A reserva pública, a retomada após login, a agenda do balcão, a remarcação e as folgas usam o fuso cadastrado em `barbearia.fuso_horario`. Em **Meus agendamentos**, cada reserva usa o fuso da sua barbearia.
- A vigência das promoções, os históricos de clientes e profissionais, os indicadores, a conferência diária, os lançamentos, as comissões e as despesas recorrentes seguem o calendário da loja. Uma data de nascimento permanece uma data civil.
- Os períodos incluem o início e excluem o início do período seguinte. O banco recebe instantes com deslocamento explícito. Para indicadores globais e auditoria da plataforma, a referência é São Paulo, como nos alertas administrativos.

### Recarregar a Agenda após uma falha

Se aparecer **Não foi possível consultar o fuso da barbearia**, clique em **Tentar de novo** para recuperar a configuração. A Agenda mantém a data selecionada, a visualização e os filtros. Todas as visões da Agenda aguardam o fuso cadastrado antes de consultar os atendimentos.

Se aparecer **Não foi possível carregar a agenda**, clique em **Tentar de novo**. A Agenda repete a consulta do período selecionado e mantém a visualização, a busca por cliente e o filtro de profissional. Enquanto os dados estiverem indisponíveis, os totais ficam ocultos.

O aviso **Aguardando conexão** indica que a consulta será retomada quando a conexão voltar. Se a consulta carregar agendamentos e nenhum deles corresponder à busca ou ao filtro, a Agenda pede que você ajuste os filtros.

### Remarcar um atendimento

Na **Agenda**, abra um agendamento confirmado, clique em **Remarcar** e escolha a nova data e o horário disponível no fuso da barbearia. Donos e gerentes podem fazer essa alteração. O atendimento mantém o profissional, a duração e o status. Se outra reserva ocupar o horário, o painel avisa e preserva o agendamento anterior. O sino apresenta o aviso mais recente de remarcação daquele atendimento. Se cliente e profissional usam a mesma conta, chega um único aviso que abre **Meus agendamentos**. Quem fez a alteração não recebe esse aviso.

### Conferir atendimentos a lançar no Financeiro

Na visão de gestão do **Financeiro**, o bloco de atendimentos a lançar confere os atendimentos concluídos do período. A mensagem de que todos já estão lançados aparece somente quando a consulta termina com sucesso e não encontra pendências.

Se a consulta falhar, o bloco exibe **Não foi possível conferir os atendimentos**. Clique em **Tentar de novo** para repetir só essa consulta no período selecionado.

### Usar a Conferência diária

Donos e gerentes podem abrir **Financeiro → Conferência diária** e escolher uma data. O botão **Hoje** volta ao dia atual no fuso cadastrado da barbearia.

- **Entradas por forma de pagamento.** Os totais usam a data do lançamento e incluem as entradas com forma de pagamento **Não informada**.
- **Atendimentos concluídos a lançar.** A lista usa a data agendada do atendimento. Se o atendimento já tem uma receita vinculada, ele sai das pendências mesmo quando o lançamento tem outra data.

O recorte vai da meia-noite do dia selecionado até a meia-noite seguinte, que já pertence ao próximo dia. Para registrar ou editar um lançamento, use os controles da visão mensal.

## Desenvolvimento local

Use Node.js 22.12 ou superior (Node.js 24 recomendado), npm e Docker em execução. Na raiz do repositório:

```bash
npm ci
npx supabase start
npx supabase status
```

O Supabase local aplica as migrações em `supabase/migrations/` e executa o `supabase/seed.sql` para completar as contas de demonstração. Crie `.env.local` na raiz e use a URL da API e a chave pública do ambiente local:

```dotenv
VITE_SUPABASE_URL=http://127.0.0.1:54321
VITE_SUPABASE_ANON_KEY=<chave-pública-local>
```

```bash
npm run dev
```

Use a URL indicada pelo Vite. Para recriar a base de demonstração, `npx supabase db reset` apaga os dados do banco **local** e reaplica migrações e seed. Confirme o ambiente antes de executar o reset.

### Contas de demonstração

As contas abaixo usam a senha `senha123` no Supabase local.

| E-mail | Perfil | Acesso de exemplo |
|---|---|---|
| `ownera@cuthub.com` | `owner` | CutHub Barbearia |
| `ownerb@cuthub.com` | `owner` | Barbearia Concorrente |
| `barbeiro@cuthub.com` | `profissional` | Agenda do profissional |
| `cliente@cuthub.com` | `cliente` | Área do cliente |
| `admin@cuthub.com` | `admin_supremo` | Console da plataforma |

## Validação

### Permissões e suspensão de contas

A [migração 00040](supabase/migrations/00040_permissoes_contas_suspensas.sql)
deve ser aplicada após a 00039. Ela amplia a proteção da 00022.

| Conta | Acesso |
|---|---|
| Proprietário ativo | Cadastra clientes e profissionais e administra gestores da própria loja. O fundador e o próprio acesso são protegidos. |
| Gerente ativo | Cadastra clientes e profissionais na própria loja. Não administra gestores. |
| Profissional ativo | Mantém a agenda da própria ficha ativa no vínculo atual. Não cadastra clientes ou equipe pelas funções de gestão. |
| Cliente ativo | Consulta e gerencia as próprias reservas conforme as regras de agendamento. |
| Administração da plataforma | Suspende e reativa contas com auditoria. Mantém o acesso administrativo entre lojas. |
| Conta suspensa | Pode consultar o próprio perfil para ver o bloqueio e sair. O catálogo público continua disponível. |

A suspensão vale para novas operações no banco mesmo com sessão já iniciada.
A tela relê o perfil ao recuperar o foco e a cada minuto enquanto visível.
Ao detectar mudança de acesso, limpa os dados em cache. A reativação preserva
os vínculos. Suspender uma conta não cancela reservas nem suspende a loja.

Com o seed local, execute os testes de papéis, isolamento e reativação.

```bash
npx supabase test db --local supabase/tests/permissoes_contas_suspensas.sql
```

### Disponibilidade da agenda

Aplique a [migração 00039](supabase/migrations/00039_disponibilidade_unificada.sql)
após a 00038 e antes de publicar o frontend. A grade pública, o balcão e as
remarcações consultam a mesma regra no banco. As vagas começam a cada 15 minutos
a partir do início de cada faixa ativa e aprovada, no fuso da barbearia.
O atendimento precisa caber inteiro na faixa. Pode terminar no fechamento ou
no início de um bloqueio. Só bloqueios aprovados, gerais ou individuais, retiram
vagas. Turnos que atravessam a meia-noite permanecem fora do modelo.

O cliente confirma com `agendar_com_oferta`. Clientes antigos que ainda chamam
`agendar_como_cliente` ou `agendar_com_tentativa` precisam atualizar o fluxo
antes da migração. A remarcação preserva a duração original. A grade é
revalidada ao gravar e o banco impede que duas reservas ocupem a mesma vaga.

```bash
npx supabase test db --local supabase/tests/disponibilidade_unificada.sql
```

### Reservas do cliente

A remarcação do cliente depende da migração
[`00038`](supabase/migrations/00038_remarcacao_da_reserva_pelo_cliente.sql).
Aplique-a após a `00037` antes de disponibilizar o frontend correspondente.

```bash
npx supabase test db --local supabase/tests/remarcacao_da_reserva_pelo_cliente.sql
```

Os detalhes e o cancelamento em **Meus agendamentos** dependem da migração
[`00037`](supabase/migrations/00037_detalhes_e_cancelamento_da_reserva.sql).
Aplique-a após a `00036` antes de disponibilizar o frontend correspondente.
No Supabase local, a suíte verifica titularidade, limites de cancelamento,
reenvio, preservação do histórico e uma segunda reserva na vaga liberada.

```bash
npx supabase test db --local supabase/tests/cancelamento_da_reserva_pelo_cliente.sql
```

A recuperação de reservas depende da migração [`00034`](supabase/migrations/00034_reserva_publica_idempotente.sql). Ela grava a reserva e o resultado da tentativa na mesma transação, restringe a consulta à conta que iniciou a tentativa e devolve o mesmo resultado para reenvios com a mesma chave. Em qualquer ambiente que receba a mudança, aplique a migração antes de disponibilizar o frontend que usa as novas funções.

Antes de publicar a versão com fusos por loja, aplique a migração [`00036`](supabase/migrations/00036_fuso_nas_visoes_publicas.sql) após a `00035`. Ela acrescenta `fuso_horario` às visões `barbearia_publica`, `promocao_publica` e `meus_agendamentos`. Os filtros de visibilidade e os instantes já gravados são preservados.

A revisão de preço e duração depende da migração [`00035`](supabase/migrations/00035_revisao_preco_duracao_reserva.sql). Ela usa o registro de tentativas da `00034` e valida a oferta na mesma transação que grava a reserva. Em um ambiente novo, aplique as duas em ordem antes de disponibilizar o frontend atualizado.

Com `.env.local` configurado, use:

```bash
npm test
npm run lint
npm run build
```

O build executa `tsc -b` antes de gerar o bundle. Para conferir alterações de interface, abra o fluxo no navegador com o Supabase local.

Com o Supabase local iniciado e os dados de demonstração carregados, execute todas as suítes SQL. Elas desfazem os dados de teste ao terminar.

```bash
npx supabase test db --local supabase/tests/*.sql
```

### Integração contínua

O [GitHub Actions](.github/workflows/ci.yml) executa duas verificações em paralelo a cada PR e push em `feat/fase-implantacao`. Também aceita execução manual pela aba **Actions** após a integração na branch padrão.

- **Aplicação** usa Node.js 24, instala as dependências com `npm ci` e executa lint, testes, TypeScript e build. Só a etapa de testes recebe uma URL local e uma chave fictícia para inicializar o cliente Supabase.
- **Migrações e testes SQL** usa Supabase CLI 2.119.0. Em um ambiente descartável, `supabase db start` cria o banco com as migrações e o seed. O comando acima executa os arquivos pgTAP em `supabase/tests/*.sql`. Adicione novas suítes nessa pasta.

O workflow não publica a aplicação nem usa credenciais de produção. Para exigir as duas verificações antes do merge, configure a regra da branch padrão no GitHub.

## Estrutura

| Caminho | Responsabilidade |
|---|---|
| `src/App.tsx` | Rotas da aplicação |
| `src/pages/`, `src/components/` | Telas e componentes de interface |
| `src/hooks/` | Consultas, mutações e cache com TanStack Query |
| `src/services/` | Acesso ao Supabase |
| `src/lib/` | Regras reutilizáveis, autenticação e utilitários |
| `supabase/migrations/` | Schema, políticas, funções e gatilhos |

Consulte o [índice da documentação](docs/README.md), o [estado atual do projeto](docs/00-status/PROJECT_STATUS.md) e as [regras de contribuição](CLAUDE.md).
