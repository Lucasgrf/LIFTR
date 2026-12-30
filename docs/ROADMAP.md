# Roadmap — LIFTR

Este roadmap segue estritamente a política **SemVer 2.0.0** documentada em [`docs/VERSIONING.md`](VERSIONING.md). Todas as entregas planejadas para o ciclo **`1.x` (`v1.0.0` → `v1.7.0`) foram concluídas e publicadas** via GitHub Releases.

---

## Histórico de Versões Publicadas (Ciclo `1.x` — Concluído)

| Versão | Tag / Release | PR | Destaque |
| :--- | :--- | :--- | :--- |
| **`v1.0.0`** | [`v1.0.0-build.122`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.0.0-build.122) | — | Base estável v3, offline-first, IA Gemini e updater interno |
| **`v1.1.0`** | [`v1.1.0-build.123`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.1.0-build.123) | [#55](https://github.com/Lucasgrf/LIFTR/pull/55) | Correções de uso real, temporizador isométrico, regra `1×` e ergonomia |
| *Governança* | — | [#56](https://github.com/Lucasgrf/LIFTR/pull/56) | `VERSIONING.md`, `ROADMAP.md`, `08-GIT-WORKFLOW.md` e `AGENTS.md` |
| **`v1.2.0`** | [`v1.2.0-build.124`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.2.0-build.124) | [#57](https://github.com/Lucasgrf/LIFTR/pull/57) | Nota fixa, atalho de histórico, `Gerar AQ`, sync com ficha e reordenação |
| **`v1.3.0`** | [`v1.3.0-build.125`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.3.0-build.125) | [#58](https://github.com/Lucasgrf/LIFTR/pull/58) | PRs ao vivo, resumo pós-treino, Falha (`F`), Myo-Reps e carga unilateral |
| **`v1.4.0`** | [`v1.4.0-build.126`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.4.0-build.126) | [#59](https://github.com/Lucasgrf/LIFTR/pull/59) | Bi-sets/superséries e notificação interativa do descanso (`+15s` / `Pular`) |
| **`v1.5.0`** | [`v1.5.0-build.127`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.5.0-build.127) | [#60](https://github.com/Lucasgrf/LIFTR/pull/60) | Mapa corporal anatômico vetorial e volume realizado (dia/semana/mês) |
| **`v1.6.0`** | [`v1.6.0-build.128`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.6.0-build.128) | [#61](https://github.com/Lucasgrf/LIFTR/pull/61) | Detector de platô, sugestão de deload e medidas corporais |
| **`v1.7.0`** | [`v1.7.0-build.129`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.7.0-build.129) | [#62](https://github.com/Lucasgrf/LIFTR/pull/62) | **LIFTR Recap (Anual & Mensal)** Stories 9:16 com exportação PNG |
| **`v1.8.0`** | [`v1.8.0-build.132`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.8.0-build.132) | [#64](https://github.com/Lucasgrf/LIFTR/pull/64), [#65](https://github.com/Lucasgrf/LIFTR/pull/65), [#66](https://github.com/Lucasgrf/LIFTR/pull/66) | Hardening Big Tech: R8/ProGuard, observabilidade local, outbox à prova de falhas, Backup v3 + Restore, CI Android & zero infos |

*(Detalhes item a item de cada release estão em [`CHANGELOG.md`](../CHANGELOG.md).)*

### Resumo das entregas do ciclo `1.x`

- **`v1.0.0` — Base estável:** cadastro e execução de treinos/fichas, motor de progressão dupla, histórico, consistência, peso corporal, cache offline com outbox, catálogo com GIFs e updater interno via GitHub Releases.
- **`v1.1.0` — Correções de uso real & ergonomia:** tempo de treino em UTC, exercícios isométricos temporizados, `AQ` sem contar como série `1`, progressão `1×` com destaque, pop-up `Desfazer` automático, auto-reload, rótulos de equipamento em PT-BR, correção de GIFs, mini-bar persistente, `SwapExerciseSheet`, controles nativos Android e calculadora de anilhas.
- **`v1.2.0` — Fluxo rápido na academia:** nota fixa/regulagem (`personalNotes`), chip `Histórico`, gerador automático de `AQ`, *"Atualizar ficha com as mudanças de hoje?"* e reordenação de exercícios no meio da sessão.
- **`v1.3.0` — Recordes (PRs) & Tipos avançados de série:** detecção de PR ao vivo (carga, `1RM`, volume), resumo pós-treino, Falha (`F`), Myo-Reps/Rest-Pause e carga unilateral (*por lado* vs. *total*).
- **`v1.4.0` — Bi-sets & Descanso na tela de bloqueio:** superséries agrupadas com barra lateral colorida e notificação interativa Android (`+15s` / `Pular`).
- **`v1.5.0` — Mapa Corporal Anatômico & Volume Realizado:** silhueta vetorial offline (frente e costas, `1,0×` / `0,5×`), filtros por Dia/Semana (`MEV`–`MRV`)/Mês e inspeção por toque.
- **`v1.6.0` — Inteligência de Platô, Deload & Medidas Corporais:** detector de platô (3+ sessões estagnadas), recomendação de deload/variação e medidas corporais (cintura, braço, peito, coxa).
- **`v1.7.0` — LIFTR Recap (Anual & Mensal):** 5 slides Stories **9:16** (Capa, Tonelagem, Mapa Corporal, Top 3 Evoluções e Poster) com exportação PNG em 1 toque via share sheet nativo Android.

---

## Pós-`v1.7.0` (Ciclo `1.x` Concluído)

Com a entrega da `v1.7.0`, todo o roadmap planejado para `1.x` está encerrado. Evoluções futuras permanecem como **`1.8.0+`** (incrementos `MINOR`/`PATCH`) sem exigir `2.0.0`. Candidatos naturais mapeados em [`docs/design/technical-debt.md`](design/technical-debt.md):

- **Qualidade & Refatoração:** modularização de `logged_set_row.dart`, substituição de `GestureDetector` no-op por `TapRegion` e revisão dos `catch` suspeitos em `data/` e `providers/`.
- **Observabilidade:** integração opcional de crash reporting (Sentry/Crashlytics) no `appErrorLogger` em builds `release`.
- **Sincronização na nuvem (opcional):** migração de marcadores locais de `v1.3`–`v1.6` (medidas corporais, carga unilateral, bi-sets e falha) para colunas Postgres dedicadas quando houver necessidade de sincronização entre múltiplos dispositivos.

---

## Quando subir para `v2.0.0` (Critérios de `MAJOR`)

Conforme [`docs/VERSIONING.md`](VERSIONING.md), a **`v2.0.0`** não está presa a um número fixo de features `1.x` — depois de `1.9.0` vem `1.10.0`. Ela só deve ser lançada quando houver uma **virada de geração real** do LIFTR, como:
- Novo motor de periodização/mesociclos completos com quebra ou migração estrutural do modelo de dados.
- Redesign amplo da arquitetura de navegação/visual do app.
- Novo pilar de produto (ex.: comunidade/social entre usuários, modo coach multi-aluno ou app companheiro para Wear OS / smartwatch).
