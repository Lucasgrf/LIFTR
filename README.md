# LIFTR — Diário de Treino Offline-First (`v1.8.0`)

> **Abra o app, veja o próximo treino da fila, registre suas séries (com timer de descanso na tela de bloqueio e suporte offline) e acompanhe sua progressão — do primeiro treino ao Recap anual.**

App open-source em **Flutter + Supabase** focado no ciclo central: **treino → registro → progressão, corpo e retrospectiva**, com gerador opcional de fichas por IA (Gemini) via Edge Function e distribuição direta de APK Android via GitHub Releases (sem Play Store).

---

## Release `v1.8.0` (Android APK) & Demo Web (Vercel)

- **Android APK (`v1.8.0`):** publicado automaticamente via [GitHub Releases](https://github.com/Lucasgrf/LIFTR/releases) (`.github/workflows/release-apk.yml`) com **R8 + `shrinkResources`**, assinatura `arm64`, checksum SHA-256 obrigatório (*fail-closed*) e autoatualizador embutido no app (`AppUpdateService`).
  - Release mais recente: [`v1.8.0-build.132`](https://github.com/Lucasgrf/LIFTR/releases/tag/v1.8.0-build.132)
  - Histórico completo de mudanças: [`CHANGELOG.md`](CHANGELOG.md)
  - Roadmap e critérios de versionamento: [`docs/ROADMAP.md`](docs/ROADMAP.md) · [`docs/VERSIONING.md`](docs/VERSIONING.md)
- **Demo Web (Vercel):** [liftr-demo.vercel.app](https://liftr-demo.vercel.app)
  - **Dados 100% locais no navegador:** a demo roda com `--dart-define=DEMO_MODE=true`, pula a tela de login com um perfil pré-carregado (*Atleta Demo — Hipertrofia*), salva fichas, sessões, cargas e peso apenas no `SharedPreferences` do navegador e oferece o botão **Resetar** no topo para restaurar os dados iniciais. Nenhuma leitura ou escrita pessoal vai para o banco de produção.
  - **IA real na demo:** o assistente **Montar programa com IA** chama a Edge Function `generate-workout-plan` no Supabase (com rate limit de 5 gerações/hora por IP e catálogo público base) e salva o programa gerado localmente para você abrir e testar na hora.

<p align="center">
  <img src="docs/images/demo-home.png" alt="LIFTR Demo Web — Tela Hoje" width="320" />
</p>

---

## Funcionalidades (`v1.0.0` → `v1.7.0`)

### Execução na academia (`v1.0.0`–`v1.4.0`)
- **Fila rotativa de treinos:** carrossel e fila contínua de fichas (*Hoje* / *Treino*) sem punir dias pulados.
- **Cronômetro de descanso nativo (Android):** alerta com som/vibração e notificação interativa na tela de bloqueio com botões **`+15s`** e **`Pular`** (`RestTimerAlarmReceiver.kt`).
- **Exercícios isométricos temporizados:** cronômetro ao vivo (`Start` / `Pausar` / `Retomar` / `Concluir` / `Zerar`) para exercícios por tempo (ex.: prancha, pegada estática).
- **Aquecimento (`AQ`) inteligente:** séries de aquecimento não contam como série `1`; gerador em 1 toque (`Gerar AQ`) cria a rampa progressiva conforme a carga alvo.
- **Agilidade durante a sessão:** nota fixa / regulagem de máquina (`personalNotes` offline-first), atalho inline **`Histórico`**, reordenação de exercícios no meio do treino (drag-and-drop + botões `Subir`/`Descer`), troca rápida por mesmo músculo (`SwapExerciseSheet`), miniatura GIF clicável, mini-bar persistente e calculadora de anilhas.
- **Sincronização opcional com a ficha:** ao finalizar a sessão, pergunta *"Atualizar ficha com as mudanças de hoje?"* quando houve adições, trocas, mudanças de séries ou reordenação.
- **Bi-sets / Superséries:** agrupamento de 2+ exercícios com barra lateral colorida; o descanso dispara apenas ao concluir o par/bloco.
- **Controles nativos de sessão:** opções de manter tela acesa, som e vibração ao fim do descanso.
- **Biblioteca local de GIFs e previews:** exercícios curados com animações embutidas para consulta offline.

### Progressão, Recordes & Inteligência (`v1.1.0`, `v1.3.0`, `v1.6.0`)
- **Dupla progressão determinística:** regra `1×` no topo da faixa com banner de destaque e pill `↑ +X kg`.
- **Tipos avançados de série:** Normal, Aquecimento (`AQ`), Drop-set, **Falha (`F`)** e **Myo-Reps / Rest-Pause**.
- **Carga unilateral:** configuração *por halter/lado* vs. *total* com cálculo consistente de volume.
- **Recordes pessoais (PRs):** detecção ao vivo de recorde de carga máxima, `1RM` estimado e volume da série, com meta contextual e selo pós-treino na `SessionSummaryScreen`.
- **Detector de platô & Deload:** sinaliza exercícios estagnados (3+ sessões sem evolução ou queda de performance) e recomenda deload controlado (`-10%` / `-15%`), variação de exercício ou ajuste da faixa de repetições.

### Corpo, Progresso & LIFTR Recap (`v1.5.0`–`v1.7.0`)
- **Mapa corporal anatômico vetorial (100% offline):** silhueta frente e costas com regiões musculares coloridas por intensidade (`1,0×` primário, `0,5×` secundário) nos temas claro e escuro.
  - **Dia (Treino):** exibido na `SessionSummaryScreen`.
  - **Semana (7 dias):** comparação de séries válidas contra a faixa de hipertrofia (`MEV`–`MRV`).
  - **Mês (30 dias):** equilíbrio entre empurrar vs. puxar e superior vs. inferior.
  - Toque no músculo para inspecionar os exercícios e séries que somaram volume.
- **Peso & Medidas corporais:** histórico e tendência de peso com faixa da meta hachurada + registro de cintura, braço, peito e coxa.
- **LIFTR Recap (Anual & Mensal):** experiência interativa estilo **Stories 9:16** com 5 slides (Capa, Tonelagem com analogias, Mapa Corporal, Top 3 Evoluções e Poster 9:16) usando a ficha amarela e o carimbo `FEITO`, com exportação **PNG** em 1 toque via share sheet nativo Android.

### Offline-first, Backup & Distribuição
- **Offline-first isolado por conta:** caches locais e outbox de sincronização em `SharedPreferences` segmentados por `userId`.
- **Backup e exportação JSON:** exportação completa de dados diretamente em *Configurações*.
- **Gerador de programas com IA (Gemini):** Edge Function grounded no catálogo real de exercícios.
- **Atualizador interno (sideload Android):** consulta a última GitHub Release, valida SHA-256 e instala o APK assinado sem depender da Play Store.

---

## Arquitetura

- **`app/`** — Cliente Flutter (Riverpod, GoRouter, cache local e outbox em `SharedPreferences`, serviços puros de domínio para progressão, platô/deload, mapa corporal e Recap).
- **Canais nativos Android (`app/android/app/src/main/kotlin/.../MainActivity.kt`):**
  - `com.personalfitnessos.liftr/app_updater` — versão instalada, cache, permissão e instalação de APK via `FileProvider`.
  - `com.personalfitnessos.liftr/rest_timer_alert` — alarme exato, notificação interativa (`+15s` / `Pular`), som e vibração (`RestTimerAlarmReceiver.kt`).
  - `com.personalfitnessos.liftr/device_keep_awake` — `FLAG_KEEP_SCREEN_ON` durante a sessão.
  - `com.personalfitnessos.liftr/share` — compartilhamento seguro de PNGs em `cacheDir/recaps/` via `FileProvider` + `ClipData`.
- **`supabase/migrations/`** — Schema Postgres + RLS multi-usuário (isolado por conta via Supabase Auth).
- **`supabase/functions/generate-workout-plan/`** — Edge Function Deno que monta fichas de treino com Gemini restritas ao catálogo real de exercícios (`exercises`), com suporte seguro a `x-liftr-demo: true` e rate limit por IP.
- **`.github/workflows/`** — Automação CI/CD:
  - `ci.yml` — análise estática e testes Flutter + checks Deno.
  - `release-apk.yml` — build assinado `arm64`, SHA-256 e publicação automática no GitHub Releases ao mesclar alterações de `app/**` na `main`.
  - `deploy-web.yml` — deploy da Demo Web (Vercel).

---

## Índice da Documentação

| Documento | Descrição |
| :--- | :--- |
| [`CHANGELOG.md`](CHANGELOG.md) | Histórico detalhado de releases (`v1.0.0` → `v1.7.0`) |
| [`docs/ROADMAP.md`](docs/ROADMAP.md) | Roadmap completo do ciclo `1.x` (concluído) e critérios para `2.0.0` |
| [`docs/VERSIONING.md`](docs/VERSIONING.md) | Política de versionamento SemVer 2.0.0 e pipeline de release |
| [`docs/architecture/08-GIT-WORKFLOW.md`](docs/architecture/08-GIT-WORKFLOW.md) | GitHub Flow obrigatório e padrão Conventional Commits |
| [`docs/00-PROJECT-OVERVIEW.md`](docs/00-PROJECT-OVERVIEW.md) | Visão do produto, princípios e módulos entregues |
| [`docs/01-TECH-STACK.md`](docs/01-TECH-STACK.md) | Stack real, dependências, canais nativos e distribuição |
| [`docs/architecture/02-ARCHITECTURE.md`](docs/architecture/02-ARCHITECTURE.md) | Clean Architecture feature-first, persistência, rotas e testes |
| [`docs/architecture/07-ADR.md`](docs/architecture/07-ADR.md) | Architecture Decision Records (`ADR-001` → `ADR-013`) |
| [`docs/design.md`](docs/design.md) | Identidade visual LIFTR v3 e especificação tela a tela |
| [`docs/design/technical-debt.md`](docs/design/technical-debt.md) | Dívida técnica mapeada, compliance e auditorias |
| [`AGENTS.md`](AGENTS.md) | Regras de engenharia, UI guardrails e verificação para agentes |

---

## Como rodar

### 1. App Flutter (`app/`)

```bash
cd app
flutter pub get

# Análise estática estrita (0 erros, 0 warnings, 0 infos) e suíte completa (586 testes)
flutter analyze
flutter test

# Rodar com Supabase conectado
flutter run \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-anon-key
```

### 2. Demo Web local & Deploy na Vercel

```bash
cd app
flutter build web --release \
  --dart-define=DEMO_MODE=true \
  --dart-define=SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=your-anon-key

# Servir localmente para testar
python3 -m http.server 8080 --directory build/web
```

Na **Vercel**, conecte o repositório (a raiz já possui `vercel.json` com build Flutter Web + SPA fallback para `index.html`) e configure as variáveis de ambiente `SUPABASE_URL` e `SUPABASE_ANON_KEY` (opcionalmente também via `.github/workflows/deploy-web.yml`).

### 3. Edge Function (`supabase/functions/generate-workout-plan/`)

```bash
deno lint
deno task check
deno test --allow-read --allow-env supabase/functions
```
