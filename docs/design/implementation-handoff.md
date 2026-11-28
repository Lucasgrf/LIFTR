# Handoff — design LIFTR após o PR #44

Este documento registra o estado conhecido da implementação do design v3 e o trabalho que falta para outro agente continuar sem depender do histórico da conversa. `docs/design.md` continua sendo a especificação visual canônica; este handoff é o diário de estado e de pendências.

## 1. Ponto de partida

- O PR [#44](https://github.com/Lucasgrf/LIFTR/pull/44) foi mesclado em `main` em 2026-11-28.
- Merge commit: `2efb80445f88cbb4936e2d2faf5e377556718a12`.
- O último commit do PR é `f04083e` (`test(design): compare HTML captures across renderers`).
- A branch de continuação desta documentação é `docs/design-handoff-2026-11`, criada sobre `main` após `git pull --ff-only origin main`.
- O commit `f04083e` altera somente testes: nenhuma tela de produção ou imagem de referência HTML foi alterada nele.
- O HTML entregue pelo usuário está em `/home/lucasferreira/Videos/LIFTR/files/liftr-identidade-v3.html`. As imagens extraídas para os testes estão em `app/test/design/reference/`.

Antes de editar qualquer coisa em `app/lib/**`, ler `AGENTS.md`, `docs/design.md`, `docs/design/brand-guide.md`, `docs/design/anti-ai-slop-playbook.md` e `docs/design/design-qa-checklist.md`.

## 2. O que entrou no PR #44

O PR aplicou a identidade baseada em ficha, pauta, baralho, rampa e tinta azul às fundações visuais e a vários fluxos do app. Entre os arquivos e áreas alterados estão:

- Tema, tipografia Familjen Grotesk, paleta, geometria e componentes compartilhados.
- Abertura e assets vetoriais de marca; telas de acesso e cadastro.
- Hoje, lista de treinos, detalhe do treino, fila, fichas vazias e resumo de sessão.
- Gráficos e vistas de Exercícios, Consistência e Peso.
- Sessão, folhas de seleção/registro e fluxos de cardio/importação/exportação.
- `docs/design.md` e dez imagens de referência HTML em `app/test/design/reference/`.

O resumo acima é inventário do PR, não evidência de revisão visual completa de cada rota ou estado. O teste de captura existente cobre apenas os dez itens listados na próxima seção.

## 3. Estado real do gate de paridade

### Capturas cobertas

`app/test/design/html_reference_dashboard_test.dart` compara estas imagens em `390 × 844`:

| Captura | Rota/estado | Diferença binária observada antes do comparador tolerante |
|---|---|---:|
| `html-01-today-light.png` | Hoje, tema claro | 7,59% |
| `html-02-workout-detail.png` | Detalhe/ficha completa | 8,61% |
| `html-03-session-summary.png` | Resumo/registro de sessão | 10,50% |
| `html-04-training-queue.png` | Lista/baralho de treinos | 8,84% |
| `html-05-progress-exercises.png` | Progresso, Exercícios | 7,59% |
| `html-06-progress-consistency.png` | Progresso, Consistência | 5,43% |
| `html-07-progress-weight.png` | Progresso, Peso | 8,31% |
| `html-08-today-dark.png` | Hoje, tema noite | 6,77% |
| `html-09-first-access.png` | Hoje sem ficha | 7,09% |
| `html-10-brand-splash.png` | Abertura | 0,70% |

Esses números são a taxa de pixels em que a captura Flutter e o PNG HTML diferem em qualquer canal RGB; não significam que essa fração inteira esteja visualmente fora de lugar. A comparação manual mostrou contornos de texto/vetores e pequenos deslocamentos como principais fontes do resíduo.

### Por que a CI está verde

O arquivo `app/test/design/html_reference_comparator.dart`, integrado em `f04083e`, aceita uma captura quando **ambas** as condições são verdadeiras:

- pixels divergentes `<= 11%`;
- erro médio RGB `<= 7` níveis por canal.

Isso é uma tolerância de rasterização entre Flutter e Chromium. As dez imagens de referência continuam sendo as PNGs originais do HTML. A suíte completa passou com **499 testes**; os jobs Flutter Analyze & Test e Deno também passaram no SHA `f04083e`.

**Conclusão de estado:** CI verde não equivale a igualdade binária das imagens. A comparação byte a byte ainda divergia de `0,70%` a `10,50%`. `docs/design.md` mantém o gate de paridade visual mais estrito; o próximo agente deve preservar a distinção, revisar as capturas e não aumentar os limites só para manter a CI verde.

## 4. O que ainda falta revisar ou comprovar

Os itens abaixo são pendências de evidência visual. Eles não afirmam que todos estão visualmente errados; indicam que o PR não deixou uma captura HTML dedicada ou revisão documentada para esses estados.

### Prioridade 0 — resolver o resíduo das dez capturas

1. Abrir lado a lado cada PNG de `app/test/design/reference/` e a captura Flutter atual.
2. Separar erro real de geometria/cor/texto de rasterização. Não sobrescrever os PNGs HTML com capturas Flutter.
3. Se houver desvio real, ajustar a tela e manter o limiar atual do comparator; registrar rota, causa, resultado e captura revisada.
4. Se o resíduo for apenas do renderer, manter o limite documentado e explicar a evidência. Não declarar “pixel-perfect” só porque o comparador tolerante passa.

### Prioridade 1 — telas e estados sem teste de captura HTML

Estas rotas e superfícies existem no app, mas não têm imagem dedicada no teste de referência HTML:

| Grupo | Rotas/estados a revisar | Referência/padrão a seguir |
|---|---|---|
| Acesso | `/login`, `/register`, `/reset-password`, `/onboarding` | Wordmark vetorial, formulário editorial, papel/noite, campos e escolhas pautados/chips. Cobrir erro, loading, confirmação, teclado e etapas do onboarding. |
| Programa e formulários | `/training/new`, `/training/:planId`, `/training/:planId/add-workout`, `/training/:planId/workout/:workoutId/add-exercise`, `/training/:planId/workout/:workoutId/exercise/:exerciseId/configure-sets`, `/training/ai-generator` | Baralho e ficha do HTML; listas pautadas e inputs do sistema visual. Revisar dados longos, validação, resultado/edição e estados offline. |
| Sessão ativa | `/session/:sessionId` | O HTML descreve ficha focada, registro em tinta azul, timer e ação imediata; não há captura HTML de sessão ativa. |
| Sheets de treino | Escolher/pular ficha em Hoje, trocar exercício, finalizar/descartar sessão, importar/exportar, trocar programa, editar séries | O HTML contém a folha aberta de seleção em Hoje. Os demais sheets devem seguir o mesmo padrão de folha, puxador, divisor e CTA; criar capturas de estado aberto quando houver referência comparável. |
| Histórico adicional | Opção “Treinos” no controle segmentado da rota `/history`; sheet `ExerciseHistoryModal` | A quarta opção não tem artboard próprio: usar Registro do treino como padrão e listar sessões em fichas cronológicas. |
| Comparação e cardio | `/weekly-comparison`, sheet de registrar cardio | Seguir lista editorial e formulário pautado; conferir carregando, vazio, erro, sucesso e teclado. |
| Biblioteca | `/exercises`, `/exercises/new`, `/exercises/:exerciseId` | Busca/chips, lista sem cards repetidos, diagrama existente, detalhes e validações. |
| Conta | `/profile`, `/settings` e sheets de dados/avatar/confirmação | Grupos de linhas com divisores; revisar claro/noite, estados selecionados, erros e ações destrutivas. |
| Estados transversais | loading, erro, offline/pendente, empty, sucesso, teclado, texto longo e escalado | Aplicar checklist de `design-qa-checklist.md` e os requisitos de `AGENTS.md`. |

### Prioridade 2 — interações representadas no HTML

- Capturar a folha “Escolher a ficha de hoje” aberta e validar “Pular”, seleção por rádio, atualização de cor/posição/CTA e foco/fechamento.
- Validar a animação da rampa e do carimbo com movimento normal e reduzido; confirmar que nenhuma ação de treino aguarda animação.
- Conferir controles de editar/iniciar na ficha completa e a atualização do carimbo no registro da sessão.
- O HTML também mostra notificação, cartão de compartilhamento e mensagem gerada. São exemplos de marca/voz, não autorização para criar integração nova. Verificar apenas as capacidades que já existem no app e não prometer WhatsApp não implementado.

### Prioridade 3 — revisão de marca e plataforma

- Revisar os paths, `viewBox`, proporção, área de proteção e leitura em tamanho pequeno dos SVGs em `app/assets/icons/` contra o HTML.
- Conferir lockup claro/noite e usos em login, abertura e telas compactas.
- Confirmar que assets Android/iOS de abertura e ícone refletem as decisões do HTML; a existência de mudanças no PR não substitui essa inspeção em tamanho real.

## 5. Referências e arquivos para continuar

- Especificação e mapa tela a tela: [`../design.md`](../design.md).
- Marca/tokens: [`brand-guide.md`](brand-guide.md).
- Crítica e qualidade: [`design-qa-checklist.md`](design-qa-checklist.md).
- Princípios anti-slop: [`anti-ai-slop-playbook.md`](anti-ai-slop-playbook.md).
- Comparador e imagens: [`../../app/test/design/html_reference_comparator.dart`](../../app/test/design/html_reference_comparator.dart), [`../../app/test/design/html_reference_dashboard_test.dart`](../../app/test/design/html_reference_dashboard_test.dart), [`../../app/test/design/reference/`](../../app/test/design/reference/).
- Rotas atuais: [`../../app/lib/routing/app_router.dart`](../../app/lib/routing/app_router.dart); shell e dock: [`../../app/lib/routing/app_shell.dart`](../../app/lib/routing/app_shell.dart).
- Fonte HTML local do usuário: `/home/lucasferreira/Videos/LIFTR/files/liftr-identidade-v3.html`.

## 6. Como verificar a continuação

Para revisar as dez referências:

```bash
cd app
/tmp/flutter/bin/flutter test test/design/html_reference_dashboard_test.dart --reporter expanded
```

Para alterações Flutter:

```bash
cd app
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

Para documentação compartilhada, seguir também os comandos Deno de `AGENTS.md`. Não executar `--update-goldens` nas capturas `app/test/design/reference/`: elas são referência do HTML e não devem virar saída Flutter.

## 7. Sequência recomendada para outro agente

1. Ler os documentos da Seção 5 e as instruções do repositório.
2. Rodar o teste das dez capturas e salvar os artefatos de falha fora da referência; comparar por rota.
3. Fazer uma revisão visual manual de cada rota/state da Seção 4 e atualizar este handoff com evidência concreta.
4. Corrigir desvios de produto em commits pequenos; alterar comparador apenas com justificativa visual documentada.
5. Reexecutar verificação Flutter/Deno aplicável, abrir PR contra `main` e registrar claramente qualquer tolerância ainda existente.
