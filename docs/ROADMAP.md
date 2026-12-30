# Roadmap — LIFTR

Este roadmap segue estritamente a política **SemVer 2.0.0** documentada em [`docs/VERSIONING.md`](VERSIONING.md). Cada release `1.x` é incremental, enxuta e focada em entregar valor real para testar na academia antes de avançar para a próxima.

---

## Histórico de Versões Publicadas

### `v1.0.0` — Base estável
- Cadastro e execução de treinos/fichas, motor de progressão dupla, histórico, consistência, peso corporal, cache offline com outbox, catálogo com GIFs e updater interno via GitHub Releases.

### `v1.1.0` — Correções de uso real & ergonomia (`v1.1.0-build.123`, [PR #55](https://github.com/Lucasgrf/LIFTR/pull/55))
- Tempo de treino em UTC (correção do offset de +3h em BRT).
- Exercícios isométricos temporizados + cronômetro ao vivo (`Start` / `Pausar` / `Retomar` / `Concluir` / `Zerar`).
- Aquecimento (`AQ`) não conta como série `1`.
- Regra de progressão `1×` no topo da faixa com banner de destaque e pill `↑ +X kg`.
- Pop-up `Desfazer` com fechamento automático, auto-reload no resume/troca de aba, rótulos de equipamento em PT-BR e correção de GIFs.
- Mini-bar persistente de treino ativo, botão voltar minimizando sessão, menu `⋯`, `SwapExerciseSheet` ordenado por mesmo músculo, miniatura GIF clicável, toggles de tela acesa/som/vibração (nativo Android) e calculadora de anilhas.

---

### `v1.2.0` — Fluxo rápido na academia *(implementado)*
- **Nota fixa / regulagem de máquina no card da sessão:** exibição e edição offline-first de `personalNotes` (ex.: *"banco no furo 4"*, *"polia na altura 12"*) diretamente no `SessionExerciseCard` via `UpdateExerciseNotesUseCase` + cache local.
- **Atalho de histórico do exercício na sessão:** chip `Histórico` no cabeçalho/ações rápidas do exercício ativo abrindo o `ExerciseHistoryModal` já existente.
- **Gerador automático de séries de aquecimento (`AQ`):** chip `Gerar AQ` em 1 toque criando a rampa progressiva (`50% × 8`, `75% × 4`, `90% × 2` conforme a carga) sem contar como série `1` e corrigindo o bug onde o peso de um `AQ` sobrescrevia o padrão da série válida `1`.
- **"Atualizar ficha com as mudanças de hoje?":** toggle opt-in no `FinishWorkoutModal` (exibido apenas quando há trocas, adições, mudanças de séries ou reordenação) sincronizando de volta para a ficha fixa.
- **Reordenar exercícios no meio da sessão:** opção `Reordenar exercícios` no menu `⋯` com drag-and-drop e botões acessíveis `Subir`/`Descer` (`>= 48dp`).

---

## Próximas Versões (`1.x` — Evolução Incremental)

### `v1.3.0` — Recordes (PRs) & Tipos avançados de série *(implementado)*
- **Detecção de PR ao vivo:** identificar recorde de carga máxima, `1RM` estimado (aproveitando `bestEstimated1Rm`) e volume da série; exibir meta contextual (*"faça X reps para novo PR"*).
- **Resumo de PRs pós-treino:** selo discreto de PRs batidos na `SessionSummaryScreen`.
- **Novos tipos de série no seletor rápido:** expor **Falha (`F`)** e **Myo-Reps / Rest-Pause** (enum `SetType.myoRep` já existente).
- **Carga unilateral:** indicar se o peso registrado é *"por halter/lado"* ou *"total"*, com cálculo consistente de volume.

### `v1.4.0` — Bi-sets & Descanso na tela de bloqueio *(implementado)*
- **Bi-sets / Superséries agrupados:** agrupar 2+ exercícios com barra lateral colorida; descanso dispara apenas ao concluir o par/bloco.
- **Notificação interativa do descanso (Android):** cronômetro ativo na tela de bloqueio com botões **`+15s`** e **`Pular`** para controlar sem desbloquear o celular.

### `v1.5.0` — Mapa Corporal Anatômico & Volume Realizado *(implementado)*
- **Silhueta anatômica vetorial (frente & costas):** desenho em vetor (`CustomPainter`/SVG), 100% offline, compatível com temas claro e escuro, com regiões musculares pintadas em escala de intensidade (`1,0×` primário, `0,5×` secundário).
- **Filtros por período:**
  - **Dia (Treino):** exibido na `SessionSummaryScreen` mostrando o impacto da sessão concluída.
  - **Semana (7 dias):** comparação de séries válidas realizadas contra a faixa ideal de hipertrofia (MEV–MRV).
  - **Mês (30 dias):** visão geral de equilíbrio (empurrar vs. puxar, superior vs. inferior).
- **Toque no músculo:** exibe exercícios e séries que somaram volume naquela região.

### `v1.6.0` — Inteligência de Platô, Deload & Medidas Corporais *(implementado)*
- **Detector de platô:** sinalizar exercícios estagnados (3+ sessões sem evolução de carga/reps ou queda de performance com esforço elevado).
- **Sugestão de Deload:** recomendar redução controlada de carga/volume (ex.: 10–15% por 1 semana), variação do exercício ou ajuste da faixa de reps.
- **Medidas corporais:** registro e histórico de cintura, braço, peito e coxa integrados à aba de peso/progresso (`features/body`).

### `v1.7.0` — LIFTR Recap (Anual & Mensal) *(implementado)*
- **Recap interativo estilo Stories** (toque para avançar) no formato **9:16**, reaproveitando a identidade visual de ficha/carimbo `FEITO` do LIFTR.
- **Conteúdo do Recap:**
  - Total de treinos, horas treinadas e maior sequência (*streak*).
  - Tonelagem total com analogia visual (ex.: equivalente em carros/peso).
  - Mapa corporal do período + músculo mais treinado + exercício assinatura.
  - Top 3 evoluções de carga / PRs.
- **Mini-Recap Mensal** (mesmo motor do anual) e exportação PNG em 1 toque para **Instagram Stories / WhatsApp**.

---

## Quando subir para `v2.0.0` (Critérios de `MAJOR`)

Conforme [`docs/VERSIONING.md`](VERSIONING.md), a **`v2.0.0`** não está presa a um número fixo de features `1.x` — depois de `1.9.0` vem `1.10.0`. Ela só deve ser lançada quando houver uma **virada de geração real** do LIFTR, como:
- Novo motor de periodização/mesociclos completos com quebra ou migração estrutural do modelo de dados.
- Redesign amplo da arquitetura de navegação/visual do app.
- Novo pilar de produto (ex.: comunidade/social entre usuários, modo coach multi-aluno ou app companheiro para Wear OS / smartwatch).
