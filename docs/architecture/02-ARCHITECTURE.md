# LIFTR — Arquitetura do Sistema (`v1.7.0`)

## Visão Geral

O **LIFTR** adota **Clean Architecture feature-first** adaptada para Flutter, com separação clara entre `presentation`, `domain` e `data`. A camada de domínio é Dart puro (testável sem framework) e concentra os motores de progressão, platô/deload, volume muscular e retrospectiva (`LIFTR Recap`).

```mermaid
graph TB
    subgraph "Presentation Layer"
        Screens["Screens (GoRouter)"]
        Widgets["Widgets (LIFTR v3)"]
        Providers["Riverpod Providers / Notifiers"]
    end

    subgraph "Domain Layer (Dart puro)"
        Services["Domain Services\n(Progression, Plateau/Deload,\nHeatmap, LiftrRecap)"]
        UseCases["Use Cases"]
        Entities["Entities"]
        RepoInterfaces["Repository Interfaces"]
    end

    subgraph "Data Layer"
        Repositories["Repository Impls"]
        RemoteDS["Remote Data Source\n(Supabase)"]
        LocalDS["Local Data Source\n(SharedPreferences + Outbox)"]
        PlatformDS["Native Services\n(Android MethodChannels)"]
    end

    subgraph "External / OS"
        Supabase["Supabase (Postgres + RLS + Auth + Edge)"]
        Android["Android OS (AlarmManager, FileProvider)"]
    end

    Screens --> Providers
    Providers --> UseCases
    Providers --> Services
    UseCases --> RepoInterfaces
    Repositories -.->|implements| RepoInterfaces
    Repositories --> RemoteDS
    Repositories --> LocalDS
    Providers --> PlatformDS
    RemoteDS --> Supabase
    PlatformDS --> Android
```

---

## Módulos em `app/lib/features/`

| Feature | Responsabilidade Principal |
|---------|---------------------------|
| `auth` | Login, cadastro e recuperação de senha PKCE (Supabase Auth) |
| `onboarding` | Fluxo inicial de perfil, objetivo e experiência |
| `dashboard` | Tela `Hoje` com carrossel de fila rotativa e resumo |
| `training` | Programas, fichas, reordenação, fila rotativa e gerador IA (Gemini) |
| `workout_session` | Sessão ativa, séries, `AQ`, timer isométrico, bi-sets, notas fixas, descanso nativo Android e `SessionSummaryScreen` |
| `exercise_library` | Catálogo local com GIFs/previews embutidos e troca rápida |
| `progression` | `ProgressionEngine` (dupla progressão `1×`, PRs) e `PlateauDeloadService` |
| `body` | Histórico/tendência de peso (offline-first) e `BodyMeasurementsSection` |
| `history` | Aba `Progresso` (5 segmentos), `MuscleVolumeHeatmapService`, `AnatomicalBodyHeatmap`, `LiftrRecapService`, `RecapExportService` e `LiftrRecapScreen` |
| `weekly_comparison` | Comparação semanal e registro de cardio |
| `profile` | Perfil corporal e avatar |
| `settings` | Preferências, controles nativos, backup JSON e autoatualizador APK |
| `insights` / `nutrition` | Módulos legados/auxiliares presentes na árvore (fora do fluxo central da barra inferior) |

*(Widgets compartilhados em `app/lib/core/widgets/` nunca importam arquivos de `app/lib/features/**`.)*

---

## Serviços Puros de Domínio em Destaque

- **`ProgressionEngine` (`progression/domain/services/`):** dupla progressão com regra `1×` no topo da faixa, sugestão de aumento (`↑ +X kg`) e detecção de recordes (carga, `1RM` estimado, volume).
- **`PlateauDeloadService` (`progression/domain/services/`):** identifica estagnação (3+ sessões sem evolução ou queda de performance) e sugere deload (`-10%` / `-15%`), variação de exercício ou ajuste da faixa de reps.
- **`MuscleVolumeHeatmapService` (`history/domain/services/`):** agrega séries válidas realizadas (`1,0×` primário, `0,5×` secundário) por Dia (sessão), Semana (`MEV`–`MRV`) e Mês (equilíbrio empurrar/puxar e superior/inferior). Expõe `computeForSessions(...)` para reuso pelo Recap.
- **`LiftrRecapService` (`history/domain/services/`):** gera `LiftrRecapData` para períodos `Anual` e `Mensal` (treinos, horas, maior *streak*, tonelagem com analogias, músculo principal, exercício assinatura e Top 3 evoluções).

---

## Persistência Local & Convenções Zero-Migration (`1.x`)

Todas as chaves de cache e outbox em `SharedPreferences` são isoladas por `activeUserIdProvider`:

- **Sessões e peso offline-first:** `SessionLocalDataSource` e `WeightLocalDataSource` mantêm cache + fila pendente (`outbox`) sincronizada automaticamente na reconexão, resume ou troca de aba.
- **Extensões `v1.3`–`v1.6` sem migração de banco:**
  - Série até a falha (`F`): marcador `__FAIL__:1`.
  - Bi-set / supersérie: marcador `__SS__:<group>`.
  - Carga unilateral (*por lado*): `liftr_unilateral_per_side_ids_$userId`.
  - Medidas corporais (cintura, braço, peito, coxa): `liftr_body_measurements_$userId`.

---

## Canais Nativos Android (`MethodChannel`)

Implementados em `MainActivity.kt` e `RestTimerAlarmReceiver.kt`:

| Canal | Métodos Principais | Observação de Segurança |
|-------|--------------------|-------------------------|
| `com.personalfitnessos.liftr/app_updater` | `getAppVersion`, `getUpdatesCacheDir`, `canRequestPackageInstalls`, `openInstallPermissionSettings`, `installApk` | Validação `canonicalFile` em `cacheDir/updates/` + SHA-256 + `FileProvider` |
| `com.personalfitnessos.liftr/rest_timer_alert` | `requestNotificationPermission`, `scheduleCompletionAlert`, `cancelCompletionAlert`, `startOngoingTimer`, `cancelOngoingTimer`, `getNativeTimerState`, `playCompletionFeedback` | Botões `+15s` e `Pular` na tela de bloqueio |
| `com.personalfitnessos.liftr/device_keep_awake` | `setKeepScreenAwake` | `FLAG_KEEP_SCREEN_ON` |
| `com.personalfitnessos.liftr/share` | `shareImage` | Validação `canonicalFile` em `cacheDir/recaps/`, `FileProvider`, `ClipData.newUri` e `FLAG_GRANT_READ_URI_PERMISSION` no intent e chooser |

---

## Navegação (`GoRouter`)

### Barra inferior (3 destinos)
1. **`Hoje`** (`/`) — próximo treino da fila, carrossel rotativo e resumo do dia.
2. **`Treino`** (`/training`) — programas, fichas e fila de execução.
3. **`Progresso`** (`/history`) — 5 segmentos (`Exercícios`, `Peso`, `Consistência`, `Treinos`, `Corpo`) + botão **`Recap`** no cabeçalho.

### Principais rotas em `app/lib/routing/app_router.dart`
```text
/login, /register, /reset-password, /onboarding
/profile, /settings
/                                                     → Hoje (Dashboard)
/training                                             → Programas e fila
/training/new, /training/ai-generator
/training/:planId, /training/:planId/add-workout
/training/:planId/workout/:workoutId
/training/:planId/workout/:workoutId/add-exercise
/training/:planId/workout/:workoutId/exercise/:exerciseId/configure-sets
/session/:sessionId                                   → Sessão ativa
/session/:sessionId/summary                           → Resumo pós-treino + PRs + Mapa
/history                                              → Progresso (5 abas)
/weekly-comparison                                    → Comparação semanal & cardio
/recap                                                → LIFTR Recap (Stories 9:16)
/exercises, /exercises/new, /exercises/:exerciseId
```

---

## Testes e Qualidade

A suíte atual conta com **574 testes** executados automaticamente no CI (`.github/workflows/ci.yml`):

| Tipo | Cobertura |
|------|-----------|
| **Unitários** | Motores de progressão, platô/deload, PRs, mapa muscular, Recap, repositórios e datasources |
| **Widget & Acessibilidade** | Fluxos críticos em viewport `320dp` com `textScaler` `1.3x` / `2.0x` e alvos `>= 48dp` |
| **Goldens (dark & light)** | Telas principais e modais em `app/test/goldens/pngs/` |
| **Paridade v3 (`html_reference_dashboard_test.dart`)** | Verificação visual e estrutural contra a referência LIFTR v3 |
| **Edge Function (Deno)** | `deno lint`, `deno task check` e `deno test` em `supabase/functions/` |
