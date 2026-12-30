# LIFTR — Technology Stack (`v1.7.0`)

## Stack Principal

| Camada | Tecnologia | Uso Real no Repositório |
|--------|-----------|-------------------------|
| **Mobile / Web** | Flutter 3.44.4 (Dart `^3.12.2`) | App Android (`arm64`) e Demo Web estática (Vercel) a partir de codebase único |
| **Nativo Android** | Kotlin (`MainActivity.kt`, `RestTimerAlarmReceiver.kt`) | 4 `MethodChannel`s dedicados sem depender de plugins pesados de terceiros |
| **Backend / BaaS** | Supabase | PostgreSQL com RLS multi-conta, Auth, Storage e Edge Function Deno |
| **Persistência Local** | `SharedPreferences` | Caches e outbox offline-first isolados por `userId` |
| **IA Opcional** | Gemini via Edge Function Deno | `generate-workout-plan` grounded no catálogo real `exercises` |
| **CI/CD & Distribuição** | GitHub Actions + GitHub Releases + Vercel | CI (`ci.yml`), APK assinado com SHA-256 (`release-apk.yml`) e Demo Web (`deploy-web.yml`) |

---

## Estrutura Real do Monorepo

```text
LIFTR/
├── app/                                # Cliente Flutter
│   ├── android/app/src/main/
│   │   ├── kotlin/.../MainActivity.kt  # Canais nativos Android
│   │   ├── kotlin/.../RestTimerAlarmReceiver.kt
│   │   └── res/xml/file_paths.xml      # FileProvider (updates/ e recaps/)
│   ├── assets/                         # Fontes Familjen Grotesk, ícones, GIFs e previews locais
│   ├── lib/
│   │   ├── core/                       # Tema v3, erros, extensions, update/ e widgets base
│   │   ├── features/                   # 14 módulos feature-first (auth, body, dashboard,
│   │   │                               # exercise_library, history, insights, nutrition,
│   │   │                               # onboarding, profile, progression, settings,
│   │   │                               # training, weekly_comparison, workout_session)
│   │   ├── routing/app_router.dart     # Navegação declarativa (GoRouter)
│   │   └── app.dart                    # Entry point da aplicação
│   ├── test/                           # 574 testes (unit, widget, goldens, paridade HTML)
│   └── pubspec.yaml                    # Fonte da verdade da versão (1.7.0+1)
├── supabase/
│   ├── migrations/                     # Schema Postgres + RLS + reconciliação de produção
│   └── functions/generate-workout-plan/# Edge Function Deno (Gemini + rate limit demo)
├── docs/                               # Arquitetura, Design System, Roadmap, SemVer, ADRs
├── .github/workflows/                  # ci.yml, release-apk.yml, deploy-web.yml
├── CHANGELOG.md                        # Histórico de releases (v1.0.0 → v1.7.0)
├── AGENTS.md                           # Regras para agentes de código
├── vercel.json                         # Build Flutter Web + SPA fallback
└── README.md
```

---

## Dependências Reais (`app/pubspec.yaml`)

### Runtime

| Pacote | Propósito |
|--------|-----------|
| `supabase_flutter` | Auth, PostgreSQL, Storage e Edge Functions |
| `flutter_riverpod` | Gerenciamento de estado reativo (providers manuais, sem codegen) |
| `go_router` | Roteamento declarativo |
| `shared_preferences` | Cache local, outbox offline-first e preferências por conta |
| `fl_chart` | Gráficos de progressão e peso corporal |
| `archive` | Utilitários de compressão/backup |
| `cached_network_image` | Cache de imagens remotas |
| `shimmer` | Skeletons de carregamento |
| `flutter_svg` | Renderização vetorial de ícones e marca |
| `connectivity_plus` | Detecção de conectividade |
| `crypto` | Validação SHA-256 no autoatualizador de APK |
| `http` | Download de APK e chamadas HTTP auxiliares |
| `image_picker` | Seleção de avatar (câmera/galeria) |
| `intl` | Internacionalização e formatação `pt_BR` |
| `path_provider` | Diretórios temporários/cache (`updates/`, `recaps/`) |
| `url_launcher` | Abertura de links externos |
| `uuid` | Geração de IDs estáveis offline |
| `flutter_localizations` | Localização nativa Flutter (`pt_BR`) |
| `flutter_launcher_icons` | Geração do ícone adaptativo Android |

### Desenvolvimento & Testes

| Pacote | Propósito |
|--------|-----------|
| `flutter_test` | Testes unitários, de widget, acessibilidade e goldens |
| `flutter_lints` | Regras de lint (`^6.0.0`) |
| `mocktail` | Mocking em testes |

*(Nota: o projeto **não** utiliza `drift`, `freezed`, `riverpod_generator`, `build_runner`, `envied`, `flutter_animate` nem `very_good_analysis`. As variáveis `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `DEMO_MODE` são passadas via `--dart-define`.)*

---

## Camada Nativa Android (`MethodChannel`s)

Implementada em `app/android/app/src/main/kotlin/com/personalfitnessos/personal_fitness_os/MainActivity.kt` e `RestTimerAlarmReceiver.kt`:

| Canal | Responsabilidade |
|-------|------------------|
| `com.personalfitnessos.liftr/app_updater` | Consulta versão instalada, diretório `cacheDir/updates/`, permissão de instalação e abre APK via `FileProvider` |
| `com.personalfitnessos.liftr/rest_timer_alert` | Permissão `POST_NOTIFICATIONS`, alarme exato, notificação interativa (`+15s` / `Pular`), som e vibração |
| `com.personalfitnessos.liftr/device_keep_awake` | Ativa/desativa `FLAG_KEEP_SCREEN_ON` durante o treino |
| `com.personalfitnessos.liftr/share` | Valida caminho canônico em `cacheDir/recaps/` e abre share sheet (`Intent.ACTION_SEND`) com `FileProvider`, `ClipData.newUri` e `FLAG_GRANT_READ_URI_PERMISSION` |

---

## Estratégia Offline-First

Em vez de SQLite/Drift, o app usa **`SharedPreferences` isolado por `userId`**:

- Leituras rápidas a partir do cache local com atualização em background quando há rede.
- Escritas de sessão e peso enfileiradas localmente em **outbox** quando offline e sincronizadas automaticamente na reconexão / resume / troca de aba.
- Exportação de backup JSON completo em *Configurações* para portabilidade e segurança do usuário.
- Extensões incrementais `v1.3`–`v1.6` armazenadas sem exigir migrações de banco (marcadores `__FAIL__:1`, `__SS__:<group>` e chaves `SharedPreferences` dedicadas por usuário).

---

## Pipelines CI/CD & Distribuição

| Workflow | Gatilho | Ação |
|----------|---------|------|
| [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) | PRs / pushes | `flutter analyze`, `flutter test` (`574` testes) e `deno lint/check/test` |
| [`.github/workflows/release-apk.yml`](../.github/workflows/release-apk.yml) | Push na `main` em `app/**` | Build assinado `arm64`, checksum SHA-256 e GitHub Release `v<semver>-build.<100+run>` |
| [`.github/workflows/deploy-web.yml`](../.github/workflows/deploy-web.yml) | Demo Web | Build `DEMO_MODE=true` e deploy estático na Vercel |

---

## Custos & Distribuição

| Serviço | Plano | Custo |
|---------|-------|-------|
| Supabase | Free tier | R$ 0/mês |
| GitHub Actions & Releases | Repo público / CI | R$ 0/mês |
| Vercel (Demo Web) | Hobby | R$ 0/mês |
| Google Play / Apple Store | Não utilizado (sideload Android direto) | R$ 0 |
| **Total** | | **R$ 0/mês** |
