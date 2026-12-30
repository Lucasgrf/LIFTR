# Changelog — LIFTR

Todas as mudanças relevantes do **LIFTR** são documentadas neste arquivo.

O formato segue [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/) e o versionamento segue estritamente **SemVer 2.0.0** ([`docs/VERSIONING.md`](docs/VERSIONING.md)).

---

## [`1.8.0`] — 2026-12-30

Release: [`v1.8.0-build.132`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.8.0-build.132) · PRs: [#64](https://github.com/Lucasgrf/LIFTR/pull/64) (CI/Backend), [#65](https://github.com/Lucasgrf/LIFTR/pull/65) (App), [#66](https://github.com/Lucasgrf/LIFTR/pull/66) (R8 Play Core)

### Adicionado
- **Observabilidade & Diagnóstico local zero-cost (`DiagnosticLogBuffer`):** ring buffer em memória (200 eventos) com redação automática de tokens, JWTs, e-mails e query params secretos; hooks globais `runZonedGuarded`, `FlutterError.onError`, `PlatformDispatcher.instance.onError` e `ErrorWidget.builder` em PT-BR no `main.dart`.
- **Backup v3, Restore & Diagnóstico em `SettingsScreen`:** exportação inclui `body_measurements`, `unilateral_exercise_ids`, `exercise_personal_notes`, `cardio_logs`, `weekly_snapshots` e `set_templates`, exibe avisos explícitos se alguma fonte falhar, compartilha `.json` via share sheet nativo Android (`shareFile`), adiciona **Restaurar backup (JSON)**, **Exportar diagnóstico** (sem PII) e **Limpar cache temporário**.
- **Android / R8 / ProGuard Hardening:** `isMinifyEnabled = true`, `isShrinkResources = true`, `proguard-rules.pro`, `android:allowBackup="false"`, `network_security_config.xml` (sem cleartext), `SCHEDULE_EXACT_ALARM`, `onRequestPermissionsResult` real para `POST_NOTIFICATIONS`, guard `isFinishing || isDestroyed`, cleanup de `Ringtone` e compartilhamento seguro em `cacheDir/exports/`.
- **Outbox & Offline-First à prova de perda de dados:** lock single-flight e quarentena dead-letter (`22P02`/`23503` após 3 tentativas) em `SessionRepositoryImpl`; escrita serializada em `SessionLocalDataSource`; `WeightRepositoryImpl` preserva operações em erros `401`/`403`/`429`/`5xx`; outbox de notas pessoais (`liftr_pending_exercise_notes_v1_<userId>`) em `ExerciseRepositoryImpl`; parsing por item em `BodyMeasurementsNotifier`.
- **Updater *fail-closed*:** validação estrita SHA-256 obrigatória (match exato `${apkFileName}.sha256`), allowlist HTTPS de hosts GitHub e timeout de 30s no stream de download.
- **UX, Performance & Higiene:** `LiftrRecapScreen` com navegação entre anos/meses anteriores, `LayoutBuilder` para zona de toque esquerda e modularização em `recap_slides.dart`; `BodyMeasurementsSection` com desfazer exclusão, edição, seletor de data, observação opcional e validação por métrica; `SwapExerciseSheet` lazy (`CustomScrollView` + `SliverList.builder`); `ExerciseMovementPreview` com `cacheWidth`/`cacheHeight` e `RepaintBoundary`; banner de platô com copy `−12,5%` e botão **Dispensar nesta sessão**.
- **CI/CD & Supabase (PR #64):** job `Android Kotlin & Gradle Check`, menor privilégio (`permissions: contents: read`), `concurrency`, Node 24 (`checkout@v5`, `upload-artifact@v5`), `vercel@41`, migração SQL `20261230000001` (bucket `progress-photos` privado + RLS `(select auth.uid())` + 5 índices FK) e hardening da Edge Function `generate-workout-plan` (chave apenas via header `x-goog-api-key`, 16 KB max, disjuntor global demo, rate limit por usuário).

### Corrigido & Qualidade
- **`flutter analyze` estrito: `0` erros, `0` warnings e `0` infos** (reduzido de 86 infos; CI atualizado para bloquear qualquer issue).
- `flutter_launcher_icons` movido para `dev_dependencies`, `pubspec.yaml` ordenado, 3 arquivos mortos removidos e `if (!mounted) return;` nos `StateNotifier`s com `await`.
- `586 / 586` testes passando (nova suíte `v1_8_big_tech_hardening_test.dart`).

---

## [`1.7.0`] — 2026-12-30

Release: [`v1.7.0-build.129`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.7.0-build.129) · PR: [#62](https://github.com/Lucasgrf/LIFTR/pull/62)

### Adicionado
- **LIFTR Recap (Anual & Mensal)** (`/recap`): experiência interativa estilo Stories **9:16** com 5 slides (Capa com carimbo `FEITO`, Tonelagem com analogias visuais, Mapa Corporal Anatômico compacto, Top 3 Evoluções e Poster 9:16 de resumo).
- Alternância entre períodos `Anual` e `Mensal`, navegação por toque (esquerda/direita) e botões acessíveis `Anterior` / `Próximo` (`>= 48dp`).
- `LiftrRecapService`: cálculo puro de total de treinos, horas treinadas, maior sequência (*streak*), tonelagem, analogias (`moto`, `carro`, `elefante`, `aviões`), músculo mais treinado, exercício assinatura e Top 3 evoluções (delta de carga e melhor `1RM`).
- `RecapExportService` + canal nativo Android `com.personalfitnessos.liftr/share` (`MainActivity.kt` + `file_paths.xml`): captura PNG via `RepaintBoundary` (`pixelRatio: 3.0`) em `cacheDir/recaps/` com compartilhamento seguro via `FileProvider`, `ClipData.newUri` e `FLAG_GRANT_READ_URI_PERMISSION`.
- Botão `Recap` acessível (`>= 48×48dp`, `Semantics(label: 'Abrir LIFTR Recap')`) no cabeçalho da tela `Progresso` (`HistoryScreen`).

### Corrigido
- Eliminados 4 overflows de layout no `LiftrRecapScreen` em viewport `320dp @ 2.0x` (chips em `SingleChildScrollView`, navegação inferior em `Wrap`, poster 9:16 com `TextScaler.noScaling` e cabeçalho flexível).
- Ajustado espaçamento vertical do cabeçalho da `HistoryScreen` para preservar o alinhamento exato com o controle segmentado e os temas claro/escuro.

### Testes
- `574 / 574` testes passando (novos testes unitários/widget em `v1_7_liftr_recap_test.dart`, atualização de `html_reference_dashboard_test.dart` e 4 goldens da `HistoryScreen`).

---

## [`1.6.0`] — 2026-12-30

Release: [`v1.6.0-build.128`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.6.0-build.128) · PR: [#61](https://github.com/Lucasgrf/LIFTR/pull/61)

### Adicionado
- **Detector de platô (`PlateauDeloadService`):** identifica exercícios estagnados (3+ sessões sem evolução de carga/reps ou queda de performance com esforço elevado).
- **Sugestões de deload:** orientação contextual na sessão (`SessionExerciseCard`) e em `Progresso → Exercícios` para redução controlada de carga (`-10%` / `-15%`), variação do exercício ou ajuste da faixa de repetições.
- **Medidas corporais (`features/body`):** entidade, provider e UI (`BodyMeasurementsSection`) para registro e histórico de cintura, braço, peito e coxa integrados à aba `Progresso → Peso` (persistência offline por conta sem migração de banco).

### Testes
- `569 / 569` testes passando (`v1_6_plateau_deload_measurements_test.dart` + goldens `progress_weight_*_dark.png`).

---

## [`1.5.0`] — 2026-12-30

Release: [`v1.5.0-build.127`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.5.0-build.127) · PR: [#60](https://github.com/Lucasgrf/LIFTR/pull/60)

### Adicionado
- **Mapa Corporal Anatômico vetorial (`AnatomicalBodyHeatmap`):** silhueta frente e costas desenhada offline com `CustomPainter`, compatível com temas claro e escuro, em escala de intensidade (`1,0×` primário, `0,5×` secundário).
- **Filtros por período (`MuscleVolumeHeatmapService`):**
  - **Dia (Treino):** impacto da sessão na `SessionSummaryScreen`.
  - **Semana (7 dias):** comparação de séries válidas realizadas contra faixa de hipertrofia (`MEV`–`MRV`).
  - **Mês (30 dias):** equilíbrio entre empurrar vs. puxar e superior vs. inferior.
- Interação ao tocar no músculo para exibir os exercícios e séries que somaram volume na região.

### Testes
- `562 / 562` testes passando.

---

## [`1.4.0`] — 2026-12-30

Release: [`v1.4.0-build.126`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.4.0-build.126) · PR: [#59](https://github.com/Lucasgrf/LIFTR/pull/59)

### Adicionado
- **Bi-sets / Superséries agrupados:** agrupamento de 2+ exercícios com barra lateral colorida (sem migração de banco via marcador `__SS__:<grupo>`); o timer de descanso dispara apenas ao concluir o bloco.
- **Notificação interativa do descanso (Android):** cronômetro ativo na tela de bloqueio com botões **`+15s`** e **`Pular`** (`RestTimerAlarmReceiver.kt` + `MainActivity.kt`).

### Testes
- `556 / 556` testes passando.

---

## [`1.3.0`] — 2026-12-30

Release: [`v1.3.0-build.125`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.3.0-build.125) · PR: [#58](https://github.com/Lucasgrf/LIFTR/pull/58)

### Adicionado
- **Detecção de PR ao vivo:** recordes de carga máxima, `1RM` estimado e volume da série com meta contextual (*"faça X reps para novo PR"*).
- **Resumo de PRs pós-treino:** selo discreto de PRs batidos na `SessionSummaryScreen`.
- **Novos tipos de série:** suporte a **Falha (`F`)** (marcador `__FAIL__:1` sem migração de banco) e **Myo-Reps / Rest-Pause** (`SetType.myoRep`).
- **Carga unilateral:** opção *por halter/lado* vs. *total* com cálculo consistente de volume (`liftr_unilateral_per_side_ids_$userId`).

### Testes
- `550 / 550` testes passando.

---

## [`1.2.0`] — 2026-12-30

Release: [`v1.2.0-build.124`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.2.0-build.124) · PR: [#57](https://github.com/Lucasgrf/LIFTR/pull/57)

### Adicionado
- **Nota fixa / regulagem de máquina:** exibição e edição offline-first de `personalNotes` diretamente no `SessionExerciseCard`.
- **Atalho de histórico na sessão:** chip `Histórico` abrindo `ExerciseHistoryModal` sem sair do treino.
- **Gerador automático de aquecimento (`AQ`):** chip `Gerar AQ` em 1 toque criando rampa progressiva (`50% × 8`, `75% × 4`, `90% × 2`).
- **Sincronização de volta à ficha:** toggle *"Atualizar ficha com as mudanças de hoje?"* no `FinishWorkoutModal` (exibido quando há alterações na sessão).
- **Reordenação na sessão:** ação `Reordenar exercícios` no menu `⋯` com drag-and-drop e botões acessíveis `Subir` / `Descer` (`>= 48dp`).

### Corrigido
- Peso de séries de aquecimento (`AQ`) não sobrescreve mais o padrão da série válida `1`.

---

## Governança — 2026-12-29

PR: [#56](https://github.com/Lucasgrf/LIFTR/pull/56)

### Adicionado
- Política oficial de versionamento **SemVer 2.0.0** ([`docs/VERSIONING.md`](docs/VERSIONING.md)).
- Roadmap estruturado para o ciclo `1.x` ([`docs/ROADMAP.md`](docs/ROADMAP.md)).
- Documentação do **GitHub Flow** obrigatório ([`docs/architecture/08-GIT-WORKFLOW.md`](docs/architecture/08-GIT-WORKFLOW.md)) e atualização de [`AGENTS.md`](AGENTS.md).

---

## [`1.1.0`] — 2026-12-29

Release: [`v1.1.0-build.123`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.1.0-build.123) · PR: [#55](https://github.com/Lucasgrf/LIFTR/pull/55)

### Adicionado
- Exercícios isométricos temporizados com cronômetro ao vivo (`Start` / `Pausar` / `Retomar` / `Concluir` / `Zerar`).
- Regra de progressão `1×` no topo da faixa com banner de destaque e pill `↑ +X kg`.
- Mini-bar persistente de treino ativo, botão voltar minimizando a sessão e menu `⋯`.
- `SwapExerciseSheet` ordenado por mesmo músculo, miniatura GIF clicável, calculadora de anilhas e toggles nativos Android (tela acesa, som e vibração).
- Rótulos de equipamento em PT-BR e auto-reload no resume/troca de aba.

### Corrigido
- Tempo de treino em UTC (correção do offset de +3h em BRT).
- Aquecimento (`AQ`) não conta mais como série `1`.
- Pop-up `Desfazer` fecha automaticamente.
- Correção de GIFs incorretos no catálogo local.

---

## [`1.0.0`] — 2026-12-13

Release: [`v1.0.0-build.122`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.0.0-build.122)

### Adicionado
- Base estável do **LIFTR v3**: cadastro e execução de programas/fichas, fila rotativa, motor determinístico de dupla progressão, histórico, consistência, peso corporal e comparação semanal.
- Cache local + outbox offline-first em `SharedPreferences` isolados por conta.
- Biblioteca de exercícios com GIFs/previews embutidos e gerador opcional de fichas por IA (Gemini via Edge Function `generate-workout-plan`).
- Demo Web estática na Vercel (`DEMO_MODE=true`) e distribuição direta de APK Android assinado `arm64` via GitHub Releases com autoatualizador interno (`AppUpdateService` + validação SHA-256).
