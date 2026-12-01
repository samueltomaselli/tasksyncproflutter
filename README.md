# TaskSync Pro

Aplicativo Flutter de gerenciamento de tarefas, com autenticação e sincronização via Firebase e cache local via SQLite.

## Sprint 1 — Análise, Projeto e Desenvolvimento Ágil (Equipe 6)

> Este repositório foi herdado como projeto legado para a disciplina de Análise, Projeto e Desenvolvimento Ágil. Esta seção documenta o trabalho da equipe sobre o projeto original de [Hamad Anwar](https://github.com/Hamad-Anwar/Task-Sync-Pro-Flutter).

**Equipe 6:** Davi Scheuer, Gustavo Nascimento Caballero, Hallan Rauber Sbardelatti, Otavio Augusto dos Santos e Samuel Henrique Tomaselli.

### Contexto (história de usuário)

> "Um colega meu testou o app e travou na hora de ver o nome dele na tela inicial, o nome dele é só uma palavra. Além disso, hoje só dá para marcar uma tarefa como prioridade alta ou baixa, e eu preciso de um nível médio também." — relato da professora, formatado como história de usuário do TaskSync Pro.

### Requisitos da Sprint 1

| Requisito | Descrição | Estimativa (Planning Poker) | MoSCoW | Status |
|---|---|---|---|---|
| RF01 | A saudação da tela inicial não exibia o nome de usuários com nome cadastrado composto por uma única palavra, e a tela travava. | 2 | Must have | ✅ Concluído (PR #1) |
| RF02 | Adicionar um terceiro nível de prioridade (Média) para tarefas, além de Alta e Baixa. | 5 | Must have | ✅ Concluído (PR #3) |

### O que foi feito até o momento

- Análise do repositório legado herdado (app Flutter com autenticação e sincronização via Firebase e cache local via SQLite).
- Correção de erros de build e atualização de pacotes desatualizados (migração de `connectivity` para `connectivity_plus`, ajustes no seletor de datas, configuração do Firebase) para o projeto voltar a rodar em todas as máquinas da equipe.
- Pesquisa e aplicação de conceitos de Scrum e Extreme Programming (XP) ao contexto do repositório herdado.
- Levantamento e detalhamento dos requisitos RF01 e RF02 a partir da história de usuário passada pela professora, com estimativa via Planning Poker e priorização via MoSCoW.
- Organização do backlog em um quadro Kanban no Trello, com tarefas adicionais criadas a partir de bugs e melhorias observados em testes do app.
- **RF01 implementado**: exigência mínima de 2 caracteres no nome (em vez de 5), nome do usuário passa a aparecer corretamente na Home mesmo quando composto por uma única palavra, e mensagem de aviso ajustada (PR #1).
- **RF02 implementado**: seletor de prioridade estendido de Alta/Baixa para Alta/Média/Baixa, integrado tanto na criação quanto na edição de tarefas (PR #3).
- Funcionalidades extras entregues a partir dos bugs e melhorias observados nos testes: edição de tarefas já criadas (PR #2), menu lateral com logout (PR #3), correção da busca que não filtrava a lista (PR #5) e tela de perfil com nome e e-mail (PR #6).

### Vídeo de demonstração

[Vídeo demonstrando RF01 e RF02 funcionando](https://drive.google.com/file/d/1J5RTa-ySDZEJoS_Q5ESotugZLTXuZbnk/view?usp=sharing)

### Diário de bordo

Cada integrante da equipe entrega seu diário de bordo individual (modelo "Diário de Bordo") junto com esta entrega, fora deste repositório.

---

## Sprint 2 — Análise, Projeto e Desenvolvimento Ágil (Equipe 6)

> Esta seção documenta o Sprint 2 (N2). Além de atender o pedido do cliente, o foco foi a qualidade técnica: teste antes de mexer no código, refatoração com teste de regressão, revisão por Pull Request e integração contínua.

**Papéis no Sprint 2:** Samuel Henrique Tomaselli (Scrum Master), Davi Scheuer (Product Owner), Gustavo Nascimento Caballero, Hallan Rauber Sbardelatti e Otavio Augusto dos Santos (Devs).

### Contexto (pedido do cliente)

> "Uma tarefa que eu criei sumiu sem eu apagar, acho que foi quando fiquei sem internet por um tempo." — relato da professora para o TaskSync Pro.

Investigando o código, a equipe encontrou a causa: ao criar uma tarefa com rede conectada mas sem internet, o `insert` do `DbHelper` gravava só na tabela `Tasks`, chamava o Firebase sem esperar a resposta e ignorava o erro. A tarefa nunca entrava na fila de envio (`PendingUploads`) e se perdia no logout, na reinstalação ou em outro aparelho. Além disso, o app não avisava o usuário de nada.

### Sprint Goal

Garantir que uma tarefa criada pelo usuário não se perca quando a conexão falha e que o usuário seja avisado quando algo não sincronizar, sem quebrar o que já funcionava na N1.

### User Story

**Como** usuário do TaskSync Pro, **quero** que as tarefas que eu crio sem internet fiquem salvas e sejam enviadas quando a conexão voltar, **para** não perder nada e saber quando alguma tarefa ainda não foi salva na nuvem.

**Verificação INVEST**

| Critério | Como a história atende |
|---|---|
| Independente | Pode ser entregue sem depender de outras histórias do backlog. |
| Negociável | O formato do aviso (banner, mensagem, diálogo) foi decidido pela equipe junto com o PO. |
| Valiosa | Resolve a perda de dados relatada pelo cliente. |
| Estimável | O problema foi localizado no `insert` e na sincronização do `DbHelper`. |
| Pequena | Coube no Sprint 2, dividida em dois PRs (#11 e #10). |
| Testável | Cada critério de aceite abaixo tem teste automatizado. |

**Critérios de aceite**

- **Dado** que o usuário está sem internet, **quando** ele cria uma tarefa, **então** ela aparece na lista e fica na fila de envio.
- **Dado** que existe tarefa na fila de envio, **quando** a internet volta, **então** a tarefa é enviada ao Firebase e sai da fila.
- **Dado** que o envio de uma tarefa falhou, **quando** o usuário reabre o app, **então** a tarefa continua na lista e o envio é tentado de novo.
- **Dado** que existem tarefas pendentes, **quando** o usuário está na tela inicial, **então** aparece um aviso com quantas tarefas faltam sincronizar.
- **Dado** que o envio falhou, **quando** a sincronização termina, **então** o usuário recebe uma mensagem de que a tarefa ainda não foi salva na nuvem.
- **Dado** que existem tarefas pendentes, **quando** o usuário tenta sair da conta, **então** o app avisa quantas tarefas serão perdidas antes de confirmar.
- **Dado** que a gravação local falhou, **quando** o usuário cria a tarefa, **então** o erro aparece na tela e o formulário não fecha.

### Backlog do Sprint 2

| Item | Descrição | Tipo | Estimativa (Planning Poker) | MoSCoW | Justificativa | Status |
|---|---|---|---|---|---|---|
| US01 | Tarefa criada offline não pode se perder (fila de envio e nova tentativa) | Correção | 8 | Must have | É o pedido central do cliente. | ✅ Concluído (PR #11) |
| US02 | Avisar o usuário sobre tarefas não sincronizadas e proteger o logout | Funcionalidade | 8 | Must have | A falha não pode ser silenciosa, segunda parte do pedido. | ✅ Concluído (PR #10) |
| PEND01 | Prioridade em três níveis visível nos cards e compatível com dados antigos (pendência da N1) | Funcionalidade | 3 | Should have | A prioridade Média já existia desde a N1, faltava exibir e tratar valores antigos. | ✅ Concluído (PR #13) |
| SM01 | Smell 1: SQL das tabelas repetido no `onCreate` | Refatoração | 3 | Should have | Exigência da N2 e base para a migração do banco. | ✅ Concluído (PR #15 e #16) |
| SM02 | Smell 2: prioridade como texto solto no código | Refatoração | 3 | Should have | Exigência da N2 e sugestão da avaliação de pares da N1. | ✅ Concluído (PR #14) |
| SM03 | Smell 3: conversão do Firebase para tarefa duplicada | Refatoração | 2 | Should have | Exigência da N2, evita ler tarefas novas e editadas de jeitos diferentes. | ✅ Concluído (PR #16) |
| BUG01 | Colunas sem tipo e coluna `TEXT` criada por engano no banco (migração para v2) | Correção | 5 | Could have | Corrige o schema sem perder as tarefas já salvas. | ✅ Concluído (PR #15) |
| BUG02 | Testes falhando no macOS e Windows por causa do Firebase | Correção | 1 | Must have | Sem isso a suíte não rodava nas máquinas da equipe. | ✅ Concluído (PR #12) |
| CI01 | Pipeline de CI com `flutter analyze` e `flutter test` | Configuração | 2 | Must have | Exigência da N2 e compromisso da retrospectiva da N1. | ✅ Concluído (PR #9) |

**Pendências para o próximo Sprint** (bugs encontrados durante o Sprint 2):

- A mensagem de tarefa não sincronizada pode aparecer várias vezes quando a conexão volta.
- Se o primeiro envio depois de reconectar estourar o tempo limite, o app só tenta de novo quando a conexão muda outra vez ou o app é reaberto.
- A busca da tela inicial não filtra a lista.
- O botão Voltar do Android na tela de tarefas volta para a splash e trava.
- Cadastro com e-mail que tem ponto antes do @ (ex.: `nome.sobrenome@gmail.com`) quebra, porque essa parte vira caminho no Realtime Database.
- `TaskModel.fromFirebase` usa `element.value as Map` e lança erro se um nó do Firebase vier vazio.

### Definition of Done (DoD)

Uma história ou tarefa só está pronta quando:

- tem teste automatizado cobrindo o caminho principal (correção de bug com teste que falha antes e passa depois, refatoração com teste de regressão que passa antes e depois)
- não introduz code smell conhecido
- foi revisada por pelo menos um colega, com comentário registrado no próprio PR
- o CI (`dart format`, `flutter analyze` e `flutter test`) está verde
- qualquer mudança no formato de dado continua lendo os dados já salvos
- está mergeada na `main`

### Catálogo de code smells

| # | Onde está | Smell | Refatoração aplicada | Teste de regressão | Tipo |
|---|---|---|---|---|---|
| 1 | `lib/view model/DbHelper/db_helper.dart`, `onCreate` criando `Tasks`, `PendingUploads` e `PendingDeletes` | Código duplicado: a mesma lista de colunas escrita três vezes no `CREATE TABLE` | Extrair a lista de colunas para a constante `_taskColumns` e gerar as três tabelas a partir dela em `createSchema` (PR #15 e #16) | `test/db_table_columns_test.dart` (colunas das três tabelas e leitura de volta) e `test/db_schema_migration_test.dart` | Refatoração |
| 2 | `lib/view model/controller/add_task_controller.dart` e `lib/view/new task/components/title.dart`, valores `'High'`, `'Medium'` e `'Low'` escritos à mão | Obsessão por tipos primitivos: prioridade como `String` solta, um erro de digitação passa sem aviso | Substituir o texto pelo `enum Priority { high, medium, low }`, mantendo `'High'`, `'Medium'` e `'Low'` no SQLite e no Firebase para ler dados antigos (PR #14) | `test/task_model_test.dart` (valores salvos, ausentes e inválidos) | Refatoração |
| 3 | `lib/view model/controller/home_controller.dart`, listeners `onValue` e `onChildChanged` | Código duplicado: o mesmo bloco de onze linhas convertendo um nó do Firebase em `TaskModel` | Extrair o construtor `TaskModel.fromFirebase` e usar nos dois listeners (PR #16, feito em Pair Programming) | `test/task_model_from_firebase_test.dart` (todos os campos, números, campos ausentes e ida e volta) | Refatoração |
| 4 | `lib/view model/DbHelper/db_helper.dart`, checagem de conexão em `insert`, `removeFromList` e `updateAndSync` | Código duplicado com regras divergentes: quatro cópias da checagem "está online?", e o `insert` ignorava ethernet | Extrair o método único `DbHelper.isOnline()` (PR #11) | `test/db_helper_connectivity_test.dart` e `test/db_helper_edit_test.dart` | Refatoração dentro de uma correção de bug |

### Pull Requests principais

Os PRs da história, da pendência da N1 e dos smells foram revisados por um colega, com comentário no PR, e entraram com o CI verde.

- [PR #11](https://github.com/samueltomaselli/tasksyncproflutter/pull/11) — Tarefa criada sem internet entra na fila de envio e só sai quando o Firebase confirma (US01)
- [PR #10](https://github.com/samueltomaselli/tasksyncproflutter/pull/10) — Aviso de tarefas não sincronizadas, mensagem de falha e logout protegido (US02)
- [PR #13](https://github.com/samueltomaselli/tasksyncproflutter/pull/13) — Prioridade exibida nos cards e compatível com dados antigos (PEND01)
- [PR #14](https://github.com/samueltomaselli/tasksyncproflutter/pull/14) — Prioridade como enum (Smell 2)
- [PR #15](https://github.com/samueltomaselli/tasksyncproflutter/pull/15) — Migração do banco para a v2 com colunas tipadas (BUG01 e Smell 1)
- [PR #16](https://github.com/samueltomaselli/tasksyncproflutter/pull/16) — `TaskModel.fromFirebase` e tabelas geradas da lista de colunas (Smell 3 e Smell 1)

Também entraram, sem comentário de revisão registrado, por serem tarefas de configuração do ambiente (CI e execução dos testes):

- [PR #9](https://github.com/samueltomaselli/tasksyncproflutter/pull/9) — Pipeline de CI no GitHub Actions (CI01)
- [PR #12](https://github.com/samueltomaselli/tasksyncproflutter/pull/12) — Testes rodando sem Firebase em qualquer sistema (BUG02)

### Integração contínua

O workflow [`.github/workflows/ci.yml`](.github/workflows/ci.yml) roda a cada push na `main` e a cada Pull Request, com `dart format`, `flutter analyze` e `flutter test`. [Ver as execuções do CI no GitHub Actions](https://github.com/samueltomaselli/tasksyncproflutter/actions/workflows/ci.yml).

### Como rodar os testes

Na raiz do projeto:

```
flutter pub get
flutter test
```

Para rodar as mesmas verificações do CI:

```
dart format --output=none --set-exit-if-changed .
flutter analyze --no-fatal-infos
flutter test
```

A suíte tem 80 testes e roda sem Firebase, então funciona em Linux, macOS e Windows.

### Vídeo de demonstração

[Vídeo do Sprint 2: tarefa criada offline, aviso de pendência, sincronização e testes passando](https://drive.google.com/file/d/13D5coNJibfO-V3xcfeq_H6iCaEQfiVbD/view?usp=sharing)

### Diário de bordo

Cada integrante entrega seu diário de bordo individual (modelo "Diário de Bordo N2") e o Skill Radar com a coluna da N2, fora deste repositório.

---

## Sprint 3 — Análise, Projeto e Desenvolvimento Ágil (Equipe 6)

> Esta seção documenta o Sprint 3 (N3), a entrega final. O foco foi resolver o novo pedido do cliente sobre os avisos de sincronização, sem quebrar o que foi entregue na N1 e na N2, e aplicar um padrão de projeto em um problema real do repositório.

### Papéis

Pela regra da N3, quem ainda não tinha sido PO ou SM assumiu agora.

| Sprint | Product Owner | Scrum Master | Devs |
|---|---|---|---|
| Sprint 1 (N1) | Samuel Henrique Tomaselli | Hallan Rauber Sbardelatti | Davi, Gustavo e Otavio |
| Sprint 2 (N2) | Davi Scheuer | Samuel Henrique Tomaselli | Gustavo, Hallan e Otavio |
| **Sprint 3 (N3)** | **Gustavo Nascimento Caballero** | **Otavio Augusto dos Santos** | **Davi Scheuer, Hallan Rauber Sbardelatti e Samuel Henrique Tomaselli** |

No Sprint 3, o PO escreveu a User Story, o plano do release e o backlog, criou os cards no Trello e montou a documentação e a entrega. O SM conduziu o Planning Poker, revisou todos os PRs e cuidou do CI. Os Devs implementaram os itens do backlog.

### Contexto (pedido do cliente)

> "Quando a internet volta, o app me avisa a mesma coisa várias vezes, e às vezes eu fico sem saber se uma tarefa foi mesmo enviada ou se ainda está parada." — relato da professora para o TaskSync Pro.

Investigando o código, a equipe encontrou três causas:

1. **Aviso repetido:** cada rodada de sincronização que falhava chamava `onSyncFailed` de novo, mesmo com as mesmas tarefas paradas. Além disso, a tela inicial cria o `HomeController` várias vezes com `Get.put`, e cada instância registrava seus próprios listeners de conectividade, multiplicando o aviso.
2. **Sem estado por tarefa:** o banner da N2 mostrava só quantas tarefas faltavam enviar. O `getDataWithPending()` junta `Tasks` e `PendingUploads` e perdia a informação de qual tarefa estava pendente.
3. **Tarefa parada sem prazo:** quando o envio estourava o tempo limite (5 s), a tarefa ficava em `PendingUploads` e o app só tentava de novo quando a conexão mudava ou o app era reaberto. Em um Wi-Fi sem internet, isso podia nunca acontecer.

### User Story

**Como** usuário do TaskSync Pro, **quero** ver em cada tarefa se ela já foi enviada ou ainda está aguardando envio, e receber um único aviso claro quando a conexão voltar, **para** saber o que já está salvo na nuvem e o que ainda está parado.

**Verificação INVEST**

| Critério | Como a história atende |
|---|---|
| Independente | Não depende de outras histórias do backlog, só do mecanismo de fila da N2, que já estava na `main`. |
| Negociável | O formato da marca no card (ícone de nuvem com o texto "Aguardando envio") e das mensagens foi decidido pela equipe junto com o PO. |
| Valiosa | Resolve as duas metades da queixa: o aviso repetido e a dúvida sobre o estado da tarefa. |
| Estimável | As causas foram localizadas no `HomeController` e no `DbHelper` antes da estimativa. |
| Pequena | Dividida em quatro itens de 2 a 5 pontos, cada um em um PR. |
| Testável | Cada critério abaixo tem teste automatizado. |

**Critérios de aceite**

- **Dado** que existe uma tarefa que ainda não chegou ao servidor, **quando** o usuário olha a lista, **então** o card dessa tarefa mostra o ícone de nuvem "Aguardando envio". *(US01)*
- **Dado** que a tarefa já foi enviada, **quando** o usuário olha a lista, **então** o card não mostra a marca de pendente. *(US01)*
- **Dado** que o envio termina com o usuário na tela, **quando** a sincronização acaba, **então** a marca some sem precisar reabrir o app. *(US01)*
- **Dado** que há uma tarefa parada que falha no envio, **quando** a conexão volta duas vezes seguidas, **então** o usuário vê uma única mensagem "Not synced". *(US02)*
- **Dado** que o aviso já apareceu, **quando** mais uma tarefa passa a falhar, **então** aparece um novo aviso com a quantidade atualizada. *(US02)*
- **Dado** que o primeiro envio depois de reconectar estourou o tempo limite, **quando** passa o tempo de espera, **então** o app tenta enviar de novo sozinho, sem reabrir o app nem trocar de rede. *(US03)*
- **Dado** que a fila de envio está vazia, **quando** a rodada termina, **então** nenhuma nova tentativa fica agendada. *(US03)*
- **Dado** que havia tarefas pendentes, **quando** elas são enviadas, **então** o usuário vê uma mensagem com a quantidade enviada (ex.: "2 tasks synced to the cloud."). *(US04)*
- **Dado** que não havia nada pendente, **quando** a conexão volta, **então** nenhuma mensagem aparece. *(US04)*

### Plano do release

**Objetivo do release:** o usuário sabe, a qualquer momento, quais tarefas já foram enviadas e quais estão paradas, e recebe um único aviso quando a conexão volta.

**MVP**

| Item | Descrição | MoSCoW | Justificativa |
|---|---|---|---|
| US01 | Mostrar no card se a tarefa está aguardando envio | Must have | Resolve a 2ª metade do pedido ("fico sem saber se foi enviada"). O banner da N2 só mostrava a contagem. |
| US02 | Mostrar um único aviso quando a conexão volta, mesmo com a rede oscilando | Must have | É a 1ª metade do pedido ("avisa a mesma coisa várias vezes") e estava nas pendências da N2. |
| US03 | Tentar enviar de novo sozinho quando o envio estoura o tempo limite | Must have | Sem isso a tarefa fica parada sem o usuário saber por quê, que é exatamente a queixa do cliente. Também era pendência da N2. |
| REUSO01 | Aplicar o padrão Strategy na política de nova tentativa | Must have | Exigência da N3. Aplicado no código criado na US03, que é onde a regra muda por motivos próprios. |
| US04 | Avisar quando as tarefas pendentes são enviadas | Should have | Fecha o ciclo da informação (antes o app só avisava quando falhava), mas o pedido já fica resolvido sem ele. Entrou no Sprint, mas ficou parcial (ver Resultado). |

**Fica para depois (Won't have neste release)**

| Item | Descrição | Por que fica para depois |
|---|---|---|
| PEND02 | A busca da tela inicial não filtra a lista | Pendência da N2, fora do pedido do cliente. |
| PEND03 | O botão Voltar do Android na tela de tarefas volta para a splash e trava | Pendência da N2, fora do pedido do cliente. |
| PEND04 | Cadastro com e-mail com ponto antes do @ quebra (vira caminho no Realtime Database) | Pendência da N2. Exige migrar a chave das contas já cadastradas no Firebase, o que não cabia no Sprint. |
| PEND05 | `TaskModel.fromFirebase` lança erro se um nó do Firebase vier vazio | Pendência da N2, risco baixo e fora do pedido do cliente. |
| BUG03 | Tarefa excluída durante um envio lento pode voltar (ver [Resultado](#resultado-do-sprint-3)) | Encontrado na revisão do PR #22, já no fim do Sprint. |

### Sprint Goal

> O usuário sempre sabe se a tarefa foi enviada e só recebe um aviso quando a conexão volta.

### Backlog do Sprint 3

Os pontos vieram da rodada de Planning Poker conduzida pelo Scrum Master (print abaixo).

| Item | Descrição | Tipo | Planning Poker | MoSCoW | Responsável | Status |
|---|---|---|---|---|---|---|
| US01 | Card da tarefa mostra se ela está aguardando envio | Funcionalidade | 5 | Must have | Davi | ✅ Concluído (PR #20) |
| US02 | Um único aviso quando a conexão volta | Correção | 5 | Must have | Samuel | ✅ Concluído (PR #18) |
| US03 | Nova tentativa automática depois do timeout | Correção | 5 | Must have | Hallan | ✅ Concluído (PR #21) |
| US04 | Aviso de tarefas enviadas com sucesso | Funcionalidade | 2 | Should have | Samuel | ⚠️ Parcial (PR #19 e correção no PR #23; ver [Resultado](#resultado-do-sprint-3)) |
| REUSO01 | Padrão Strategy na política de nova tentativa | Refatoração | 3 | Must have | Hallan | ✅ Concluído (PR #22) |
| | **Total** | | **20** | | | |

Tarefas de entrega do Sprint (sem estimativa, divididas entre PO e SM): revisão dos PRs e CI (Otavio), README, vídeo e zip (Gustavo).

**Votação do Planning Poker**

![Votação do Planning Poker do Sprint 3](docs/sprint3/planning-poker.png)

À esquerda, a votação da US01 (cinco votos 5); à direita, a do REUSO01 (cinco votos 3). A coluna "Issues" de cada tela mostra o valor final de cada item (5 itens, 20 pontos).

### Definition of Done (DoD)

Uma história ou tarefa só está pronta quando:

- tem teste automatizado escrito antes da mudança, que falha antes e passa depois (na refatoração, teste de regressão que passa antes e depois)
- foi feita em uma branch e entrou por Pull Request, nada direto na `main`
- foi revisada por outra pessoa da equipe, com o comentário registrado no PR
- o CI (`dart format`, `flutter analyze` e `flutter test`) está verde
- os testes da N1 e da N2 continuam passando
- está mergeada na `main`

### Padrão de projeto aplicado: Strategy (REUSO01)

**Onde:** na regra que decide quanto tempo esperar antes de tentar enviar de novo as tarefas que ficaram em `PendingUploads` (criada na US03).

- [`lib/view model/services/retry_policy.dart`](lib/view%20model/services/retry_policy.dart): a interface `RetryPolicy`, com `nextDelay(int attempt)`, e a implementação `ExponentialBackoffRetryPolicy`. A espera começa em 5 s e dobra a cada rodada que falha, até no máximo 5 min.
- [`lib/view model/controller/home_controller.dart`](lib/view%20model/controller/home_controller.dart): o `HomeController` recebe a `RetryPolicy` pelo construtor, do mesmo jeito que já recebe o `syncFailedCallback`. Ele só pergunta à política quanto esperar e agenda a próxima tentativa.

**Por quê:** a regra de quando tentar de novo muda por motivos diferentes do resto do controller: pode ser outro intervalo, outro teto ou espera fixa. Com a regra fixa dentro do `HomeController`, cada mudança mexeria no controller e nos testes dele. Como Strategy, uma regra nova é só outra classe que implementa `RetryPolicy`, passada ao controller sem alterá-lo. Nos testes, uma política fake com intervalo zero faz a nova tentativa acontecer na hora, sem esperar de verdade.

**Teste de regressão:** [`test/sync_retry_test.dart`](test/sync_retry_test.dart), escrito na US03 antes da refatoração, passou antes e continua passando sem nenhuma alteração. [`test/retry_policy_test.dart`](test/retry_policy_test.dart) cobre a política exponencial e o controller usando uma política recebida.

### Testes de cada item

Todos os itens seguiram o ciclo do TDD: o commit `test:` com o teste falhando vem antes do commit da correção.

| Item | Arquivo de teste | O que o teste prova |
|---|---|---|
| US01 | [`test/pending_task_card_test.dart`](test/pending_task_card_test.dart) | Só as tarefas em `PendingUploads` ganham a marca, a marca some quando o envio termina na tela e continua quando o envio falha ou a tarefa é editada offline (9 testes). |
| US02 | [`test/sync_failure_test.dart`](test/sync_failure_test.dart), grupo `repeated reconnections` | Duas reconexões seguidas e dois `Get.put` geram uma mensagem só. Antes da correção o teste falhava com `Expected: [1] Actual: [1, 1]`. |
| US03 | [`test/sync_retry_test.dart`](test/sync_retry_test.dart) | A tarefa sai da fila sem novo evento de conexão, inclusive quando o timeout acontece ao salvar pelo formulário e quando a escrita remota nunca responde. |
| US04 | [`test/sync_failure_test.dart`](test/sync_failure_test.dart), grupo `pending tasks sent after connectivity returns` | A mensagem traz a quantidade enviada, não aparece sem pendências e não conta duas vezes a mesma tarefa. |
| REUSO01 | [`test/retry_policy_test.dart`](test/retry_policy_test.dart) e [`test/sync_retry_test.dart`](test/sync_retry_test.dart) | Teste de regressão idêntico antes e depois da refatoração. |

**Resultado do `flutter test` (114 testes passando)**

![Resultado do flutter test com 114 testes passando](docs/sprint3/flutter-test.png)

### Pull Requests do Sprint 3

Todos foram revisados e aprovados pelo Scrum Master no próprio PR e entraram com o CI verde. Nos PRs #18, #19 e #21 a revisão encontrou bugs que foram corrigidos, com teste, antes da aprovação.

- [PR #18](https://github.com/samueltomaselli/tasksyncproflutter/pull/18) — Um único aviso quando a conexão volta (US02)
- [PR #19](https://github.com/samueltomaselli/tasksyncproflutter/pull/19) — Aviso de tarefas enviadas com sucesso (US04). Mergeado na branch do #18, não na `main`; trazido para a `main` pelo [PR #23](https://github.com/samueltomaselli/tasksyncproflutter/pull/23)
- [PR #20](https://github.com/samueltomaselli/tasksyncproflutter/pull/20) — Card da tarefa mostra se ela está aguardando envio (US01)
- [PR #21](https://github.com/samueltomaselli/tasksyncproflutter/pull/21) — Nova tentativa automática depois do timeout (US03)
- [PR #22](https://github.com/samueltomaselli/tasksyncproflutter/pull/22) — Padrão Strategy na política de nova tentativa (REUSO01)

### Resultado do Sprint 3

**Sprint Goal atingido.** Os quatro itens Must have (US01, US02, US03 e REUSO01) estão na `main` com o CI verde e funcionam no aparelho: o card mostra quais tarefas aguardam envio, o aviso aparece uma vez só quando a conexão volta e o app tenta enviar de novo sozinho depois de um timeout. A US04 (Should have) ficou parcial, como explicado abaixo. A suíte passou de 80 testes (fim da N2) para 114, e os testes da N1 e da N2 continuam passando.

**O que ficou de fora e por quê**

- **US04 parcial — a mensagem de tarefas enviadas não aparece no aparelho.** Dois motivos:
  1. Os PRs #18 e #19 estavam empilhados (o #19 tinha como base a branch do #18). O #18 foi mergeado na `main` segundos antes do #19, e o #19 acabou mergeado na branch do #18, não na `main`. A equipe percebeu isso ao gravar o vídeo e trouxe o código para a `main` no [PR #23](https://github.com/samueltomaselli/tasksyncproflutter/pull/23), resolvendo os conflitos com a US03 e o REUSO01.
  2. Mesmo com o código na `main`, a mensagem raramente aparece com o Firebase de verdade. Quando um envio estoura os 5 s, a rodada desiste, mas o Firebase guarda a escrita e a conclui sozinho quando a internet volta. A tarefa sai da fila por esse caminho, e a rodada seguinte, que é quem mostraria "N tasks synced to the cloud.", não encontra mais nada para contar. Os testes da US04 passam porque usam um Firebase simulado que não guarda a escrita. O usuário continua sabendo que a tarefa foi enviada pela nuvem que some do card (US01) e pelo banner que desaparece. Corrigir isso exige contar também os envios concluídos depois do timeout, o que fica para o próximo Sprint junto com o BUG03, que tem a mesma causa.

- **PEND02 a PEND05** (busca, botão Voltar, e-mail com ponto e nó vazio no Firebase): eram pendências da N2 fora do pedido do cliente. A equipe priorizou as quatro histórias do pedido e o item de reuso, que eram o MVP.
- **BUG03 — tarefa excluída durante um envio lento pode voltar.** Na revisão do PR #22, o Scrum Master apontou que, ao soltar o lock da tarefa no timeout (correção da US03), a escrita antiga no Firebase continua rodando. Se o usuário exclui a tarefa nesse meio-tempo e a escrita antiga termina depois, a tarefa volta a existir no Firebase e o listener da tela inicial a traz de volta para a lista. A equipe reproduziu o caso em um teste local usando SQLite e um Firebase simulado, nos dois cenários (tarefa nova que só estava na fila e tarefa já enviada que foi editada). O bug só acontece com uma escrita que demora mais de 5 s e uma exclusão dentro dessa janela. Fica como o primeiro item do próximo Sprint.

### Vídeo de demonstração

[Vídeo do Sprint 3: a história do cliente funcionando no emulador, a N1 e a N2 continuando, o padrão Strategy, o `flutter test` e o que não funciona](docs/sprint3/Equipe_6_tasksyncproflutter_N3.mp4)

O arquivo também foi entregue junto com o zip na tarefa do Teams. As cenas do app foram gravadas com a versão da `main` de 30/11/2026. O trecho do `flutter test` mostra a suíte com a correção da US04 (PR #23), com 114 testes.

---

## Instalação

> **Rodando no Linux?** Veja [RUNNING_LINUX.md](RUNNING_LINUX.md) para configuração do Flutter/Android SDK via `mise`, uma correção de case-sensitivity, e como contornar um bug de foco de teclado entre o Android Emulator e o Hyprland usando `scrcpy`.

1. Clone este repositório: `git clone https://github.com/samueltomaselli/tasksyncproflutter.git`
2. Acesse a pasta do projeto: `cd tasksyncproflutter`
3. Instale as dependências: `flutter pub get`
4. **Adicione o `google-services.json`:** para configurar o Firebase, cada desenvolvedor precisa adicionar seu próprio arquivo `google-services.json`, obtido no projeto Firebase da equipe. Coloque este arquivo na pasta `android/app`.

5. **Configure a Autenticação do Firebase:**
   - Acesse o Firebase Console e crie um projeto.
   - Habilite o método de login por E-mail/Senha.
   - Adicione seu app Android ao projeto e baixe o arquivo `google-services.json`.
   - Se necessário, adicione seu app iOS e baixe o arquivo `GoogleService-Info.plist`.

6. **Configure o Firebase Realtime Database:**
   - No Firebase Console, crie um Realtime Database.
   - Defina as regras de segurança de acordo com a necessidade.
   - Atualize a configuração do Firebase no código do app Flutter.

7. Rode o app: `flutter run`

## Dependências

Principais dependências utilizadas pelo app (ver `pubspec.yaml` para a lista completa):

- **google_fonts**: acesso a uma ampla variedade de fontes do Google para a tipografia do app.
- **get**: gerenciamento de estado reativo, simplificando atualizações de UI e interações.
- **email_validator**: validação de endereços de e-mail no cadastro e login.
- **font_awesome_flutter**: biblioteca de ícones FontAwesome para os elementos visuais do app.
- **firebase_core**: inicialização e conexão do app Flutter com os serviços do Firebase.
- **firebase_auth**: autenticação de usuários.
- **firebase_database**: integração com o Firebase Realtime Database para sincronização em tempo real das tarefas.
- **shared_preferences**: armazenamento local de chave-valor no dispositivo.
- **google_sign_in** e **sign_in_with_apple**: login social via Google e Apple.
- **flutter_svg**: renderização de imagens SVG.
- **intl**: internacionalização e localização.
- **sqflite** e **sqflite_common_ffi**: banco de dados local, permitindo acesso offline e persistência de dados mesmo sem conexão com a internet (o `_ffi` dá suporte a desktop/Linux).
- **connectivity_plus**: monitoramento do estado da conexão com a internet.

## Licença

Este projeto está licenciado sob a [Licença MIT](/LICENSE).

---

### Projeto original desenvolvido por [Hamad Anwar](https://www.linkedin.com/in/hamad-anwar/), herdado e evoluído pela Equipe 6 na disciplina de Análise, Projeto e Desenvolvimento Ágil.
