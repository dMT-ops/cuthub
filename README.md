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

### Remarcar um atendimento

Na **Agenda**, abra um agendamento confirmado, clique em **Remarcar** e escolha a nova data e o horário disponível no fuso da barbearia. Donos e gerentes podem fazer essa alteração. O atendimento mantém o profissional, a duração e o status. Se outra reserva ocupar o horário, o painel avisa e preserva o agendamento anterior. O sino apresenta o aviso mais recente de remarcação daquele atendimento. Se cliente e profissional usam a mesma conta, chega um único aviso que abre **Meus agendamentos**. Quem fez a alteração não recebe esse aviso.

### Conferir atendimentos a lançar no Financeiro

Na visão de gestão do **Financeiro**, o bloco de atendimentos a lançar confere os atendimentos concluídos do período. A mensagem de que todos já estão lançados aparece somente quando a consulta termina com sucesso e não encontra pendências.

Se a consulta falhar, o bloco exibe **Não foi possível conferir os atendimentos**. Clique em **Tentar de novo** para repetir só essa consulta no período selecionado.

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

Com `.env.local` configurado, use:

```bash
npm test
npm run lint
npm run build
```

O build executa `tsc -b` antes de gerar o bundle. Para conferir alterações de interface, abra o fluxo no navegador com o Supabase local.

Com o Supabase local iniciado e os dados de demonstração carregados, execute os quatro testes SQL dos avisos de remarcação. A suíte usa uma transação e desfaz os dados criados ao terminar.

```bash
npx supabase test db supabase/tests/aviso_unico_de_remarcacao.sql
```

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
