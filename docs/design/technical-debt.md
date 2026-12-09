# Dívida Técnica — Frontend LIFTR

Registro de dívidas técnicas identificadas durante a execução da auditoria de frontend, mantidas intencionalmente fora do escopo atual para execução dedicada após as fases planejadas.

## 1. Substituir `GestureDetector` com `onTap` vazio por `TapRegion` / `onTapOutside`

- **Contexto:** Na sessão de treino (`WorkoutSessionScreen`, `SessionExerciseCard`, `RestTimerWidget` e `LoggedSetRow`), o recolhimento de uma série expandida manualmente ao tocar fora usa `GestureDetector` (`HitTestBehavior.translucent` / `HitTestBehavior.opaque` com `onTap: () {}`) para interceptar ou absorver eventos de toque na árvore do `Stack`.
- **Problema:** Interceptadores no-op dependem da ordem no `Stack` e de `HitTestBehavior` explícito para evitar que toques no `RestTimerWidget` ou no padding da linha expandida acionem `collapseSignal`.
- **Ação futura:** Substituir os `GestureDetector` com `onTap: () {}` por `TapRegion` / `onTapOutside` com um `groupId` compartilhado entre a área da série expandida e o `RestTimerWidget`.

## 2. Modularizar `logged_set_row.dart` (~2.2k linhas)

- **Contexto:** `app/lib/features/workout_session/presentation/widgets/logged_set_row.dart` concentra hoje o modo compacto, o modo expandido (com drop-set e cardio), o stepper tátil e o diálogo numérico.
- **Ação futura:** Dividir `logged_set_row.dart` em widgets dedicados e coesos (`compact`, `expanded` e `numeric_dialog`) em uma tarefa exclusiva de refatoração estrutural sem alteração visual, protegida pelos testes e goldens existentes (`baseline_goldens_test.dart`).

## 3. [Prioridade Alta] Erros em produção não são registrados remotamente (`appErrorLogger`)

- **Contexto:** Hoje o projeto não possui SDK de crash reporting configurado (Sentry ou Firebase Crashlytics ausentes do `pubspec.yaml` e de `app/lib/**`), e `appErrorLogger` em `app/lib/core/errors/user_facing_message.dart` grava apenas via `dart:developer` `log()`.
- **Impacto:** Exceções capturadas e traduzidas para o usuário em builds `release` não são enviadas para um coletor remoto de telemetria.
- **Ação futura:** Integrar um SDK de crash reporting (Sentry ou Crashlytics) e conectar `appErrorLogger` ao SDK em modo `kReleaseMode` em uma tarefa dedicada de observabilidade.

## 4. Decisão arquitetural: estado de recuperação de senha não é persistido após fechamento do app

- **Contexto:** `passwordRecoveryPendingProvider` em `app/lib/routing/app_router.dart` é mantido apenas em memória enquanto a sessão de recuperação emitida por `AuthChangeEvent.passwordRecovery` está ativa no fluxo PKCE.
- **Comportamento intencional:** Se o usuário fechar o app antes de concluir a definição da nova senha em `ResetPasswordScreen`, ao reabrir ele voltará ao fluxo normal (`/login`) e poderá solicitar um novo link via `"Esqueci minha senha"`.

## 5. Deep links de negócio desabilitados no GoRouter (`flutter_deeplinking_enabled = false`)

- **Contexto:** Tanto `app/android/app/src/main/AndroidManifest.xml` (`flutter_deeplinking_enabled = false`) quanto `app/ios/Runner/Info.plist` (`FlutterDeepLinkingEnabled = false`) desativam o tratamento automático de deep links pelo GoRouter no aplicativo inteiro para evitar conflito com os callbacks PKCE do `supabase_flutter` (`liftr://reset-password` e `liftr://auth-callback`).
- **Impacto:** O GoRouter não intercepta nem navega automaticamente quando URLs externas (`liftr://...` ou App/Universal Links HTTPS) abrem o app — somente o SDK Supabase Auth consome esses links hoje.
- **Como novos links devem ser tratados no futuro:**
  1. Manter as flags `flutter_deeplinking_enabled` / `FlutterDeepLinkingEnabled` como `false` (não reativar o roteamento cego do GoRouter, para não quebrar a troca do código PKCE pelo `supabase_flutter`).
  2. Registrar um único listener de `app_links` no bootstrap do app (`getInitialLink()` + `uriLinkStream`) que **ignore explicitamente** os URIs reservados de autenticação (`liftr://reset-password` e `liftr://auth-callback`) e faça parse/validação apenas dos caminhos de negócio (ex.: `/training/import`, `/session/...`), roteando-os imperativamente via `goRouterProvider` (`router.go(...)` / `router.push(...)`).
  3. Para notificações locais ou push, rotear pelo payload estruturado ao tocar na notificação, também diretamente via `router.go(...)` / `router.push(...)`.
  4. Declarar no `AndroidManifest.xml` e no `Info.plist` / Associated Domains apenas os hosts/caminhos suportados explicitamente pelo listener.

## 6. [BLOQUEADOR DE PUBLICAÇÃO — Prioridade Máxima] Exclusão de conta ausente no aplicativo

- **Impacto / Compliance:** Bloqueia publicação na **App Store** (Apple Guideline `5.1.1(v)` — apps que permitem criação de conta devem oferecer exclusão completa da conta dentro do app) e na **Google Play** (Política de Exclusão de Dados, que exige fluxo no app **e** uma URL web pública para solicitação externa de exclusão de conta/dados).
- **Situação atual:** Não existe botão, diálogo ou backend para excluir a conta do usuário (`auth.users`) no app; `Configurações → Conta` oferece apenas `"Sair da conta"`.
- **Solução esperada (implementar antes de submissão às lojas, NÃO nesta branch):**
  1. **Backend (Edge Function `delete-account`):** autenticar o JWT do usuário logado, executar com `service_role` a remoção dos dados do usuário nas tabelas Postgres e buckets de Storage (ex.: avatar) e chamar `auth.admin.deleteUser(userId)` para apagar o registro em `auth.users`.
  2. **Frontend (`Configurações → Conta → Excluir conta`):** exigir confirmação destrutiva via `showLiftrConfirmDialog(..., isDestructive: true)` (e reautenticação recente quando aplicável), chamar a Edge Function, limpar o banco local Drift / `SharedPreferences` da conta e encerrar a sessão redirecionando para `/login`.
  3. **Portal web (Google Play):** disponibilizar URL web pública autenticada/verificável para solicitar exclusão da conta e dos dados associados sem precisar reinstalar o aplicativo, e cadastrar essa URL no Google Play Console.

## 7. [BLOQUEADOR DE PUBLICAÇÃO NO GOOGLE PLAY — Prioridade Máxima] Atualizador próprio de APK (sideload) e permissão `REQUEST_INSTALL_PACKAGES`

- **Impacto / Compliance:** Apps distribuídos pela Google Play Store **não podem baixar nem instalar binários executáveis (APKs) fora da loja**, e o uso de `REQUEST_INSTALL_PACKAGES` é restrito pela política de segurança da Play Store.
- **Como funciona hoje:**
  1. `AppUpdateService` (`app/lib/core/update/app_update_service.dart`) consulta `https://api.github.com/repos/Lucasgrf/LIFTR/releases/latest` (silenciosamente a cada 6 horas via `AppShell` -> `checkSilentlyIfDue`, e manualmente em `Configurações → Atualizações do app`), selecionando o asset `.apk` (preferindo `arm64`) e o respectivo `.sha256` em `AppUpdateInfo.tryFromGitHubReleaseJson`.
  2. `downloadAndVerifyApk` baixa o APK para `<cacheDir>/updates/liftr-build-<N>.apk`, valida o checksum SHA-256 com `package:crypto` e aciona a instalação via `MethodChannel('com.personalfitnessos.liftr/app_updater')` no `MainActivity.kt` (`canRequestPackageInstalls`, `Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES`, `FileProvider` `${applicationId}.fileprovider` e `Intent.ACTION_VIEW` com `application/vnd.android.package-archive`).
  3. `app/android/app/src/main/AndroidManifest.xml` declara `<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>`.
- **Solução esperada (NÃO implementar nesta branch):**
  1. Separar flavors de distribuição (ex.: `play` vs `direct`/`sideload`) ou flag de build (`--dart-define`).
  2. Na build `play`, omitir `REQUEST_INSTALL_PACKAGES` do manifesto e desativar `AppUpdateService`, banner de atualização e entrada de autoatualização em `SettingsScreen`.
  3. Substituir o mecanismo nas builds da loja pela **Google Play In-App Updates API**.

## 8. [Resolvido] Exclusão de planos de treino na UI

- **Resolução:** `SwitchProgramSheet` agora expõe a ação de excluir programa (`LiftrIconName.trash`, alvo `48×48dp`), protegida por `showLiftrConfirmDialog(..., isDestructive: true)`, ativando automaticamente o próximo programa restante quando o programa ativo é excluído.

## 9–11. [Encerrado] Integração WhatsApp Coach e esquema PT-BR paralelo (`perfil` / `pesagem`)

- **Decisão aplicada:** O bot WhatsApp (`supabase/functions/orquestrador`, `whatsapp-webhook`, `cron-relatorio-semanal`, `skills/`, `evals/`) e a migração PT-BR não aplicada (`20261103000001_schema_inicial.sql`) foram removidos do repositório. O app Flutter utiliza exclusivamente `public.user_profiles` e `public.weight_entries` (agora com suporte offline-first via `WeightLocalDataSource`), e os campos mortos de WhatsApp/Nutrição foram removidos de `UserSettingsState`.

## 12. [Prioridade Máxima — Release Android] Proteção da assinatura release e backup offline da keystore

- **Chave atual verificada no GitHub Releases (`v0.1.0-build.112`, `liftr-arm64-release.apk`, 2026-11-24):**
  - Verificada com `apksigner verify --verbose --print-certs`:
    - Esquema: `APK Signature Scheme v2` (`v1: false`, `v2: true`)
    - `DN`: `CN=LIFTR, OU=Mobile, O=LIFTR, L=Sao Paulo, ST=SP, C=BR`
    - `SHA-256`: `db7f763cb8ac32a16e78b05252f03e3b10f006e5d6e598216551a7a24412ffb3`
    - `SHA-1`: `5cd3fe57da39f666e5a1577f8881fe12ce5a24ee`
    - `MD5`: `0c524842e3fd3f1a089a0d90627b6e62`
    - Chave: `RSA 2048 bits`
  - Ou seja, as releases geradas pelo CI (`.github/workflows/release-apk.yml`, que define `REQUIRE_RELEASE_SIGNING=true` e decodifica `ANDROID_KEYSTORE_BASE64`) **já são assinadas com keystore dedicada de produção** (não debug).
- **Correção aplicada nesta branch (`app/android/app/build.gradle.kts`, commit `a308088`):**
  - Antes, quando `REQUIRE_RELEASE_SIGNING` não era `"true"` e `app/android/key.properties` / variáveis `ANDROID_KEYSTORE_*` estavam ausentes (ex.: build local), `buildTypes.release` fazia **fallback silencioso para `signingConfigs.getByName("debug")`**.
  - Agora qualquer task Gradle com `"Release"` no nome (além de `REQUIRE_RELEASE_SIGNING=true`) falha imediatamente com `GradleException` explícita quando `!hasReleaseSigning`, removendo o fallback para `debug`. A compatibilidade com `.github/workflows/release-apk.yml` permanece preservada (o CI define `REQUIRE_RELEASE_SIGNING=true` e as 4 variáveis `ANDROID_KEYSTORE_*`).
- **Impacto de troca de chave & backup offline obrigatório fora do GitHub:**
  - Trocar a chave de assinatura (por exemplo, ao gerar uma nova keystore na migração para o Google Play) **quebra a atualização de todos os usuários atuais** (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`), exigindo desinstalação manual (com risco de perda de sessões/outbox locais ainda não sincronizadas). A keystore atual (`SHA-256: db7f763c...`) deve ser preservada e reutilizada/importada no Google Play App Signing.
  - **Backup offline obrigatório:** o arquivo da keystore (`liftr-release.jks`), `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD` **devem ter backup offline seguro fora do GitHub** (ex.: cofre de senhas + mídia segura), pois **Secrets do GitHub Actions não podem ser lidos de volta**. Perder a keystore ou suas senhas impede assinar atualizações compatíveis para a base já instalada.

## 13. [Resolvido — Banco de Dados] Diagnóstico real de `height_cm` e correção de `user_profiles.display_name NOT NULL`

- **Verificação em produção (`keqlezlqyxdygiqulgau`, 2026-11-27):**
  - `height_cm` (`numeric(5,1)`) **já existia** em `public.user_profiles` por *schema drift* (herdada da migração `20240115000000_initial_schema` fora do repositório) e foi reconciliada em `supabase/migrations/20261127000002_reconcile_production_schema_drift.sql`.
  - Consulta de auditoria confirmou que o upsert remoto **já funcionou**: `count(*) = 1`, `count(height_cm) = 1`, `count(weight_kg) = 1`, `count(biological_sex) = 1`, `count(age) = 1`, `count(goal) = 1`, `count(experience) = 1`, `count(activity_level) = 1`, `max(updated_at) = 2026-11-22 01:42:44.199002+00`.
- **Incompatibilidade real encontrada e corrigida:**
  - `user_profiles.display_name` era `NOT NULL` sem default em produção, enquanto as migrações locais (`20261121000004_post_first_use_fixes.sql`) definiam `display_name text` nullable. Upserts parciais sem `display_name` (como `saveProfile` com `displayName == null` ou o espelho de `uploadAvatar` em `user_profiles`) podiam falhar na verificação `NOT NULL` antes do `ON CONFLICT (id) DO UPDATE`.
  - **Solução aplicada:**
    1. Migração `20261127000001_user_profiles_nullable_display_name.sql` criada e aplicada em produção (`user_profiles_nullable_display_name`, versão `20261127061134`: `display_name` agora `is_nullable = 'YES'`).
    2. `ProfileRemoteDataSource.buildSaveProfilePayload` extraído e testado em `app/test/features/phase6_data_safety_and_flows_test.dart` contra as colunas reais de produção (`1781bf6`), complementado pelo log via `appErrorLogger` (`6bcb83a`).

## 14. [Auditoria] Inventário de `catch (_)` e blocos `catch` vazios em `app/lib/**/data/**` e `app/lib/**/providers/**`

Levantamento completo nos 53 arquivos Dart de `app/lib/**/data/**` e `app/lib/**/providers/**` (após migração de `saveProfile` para `appErrorLogger` no commit `6bcb83a`): **41 ocorrências** (**14 suspeitas** e **27 aceitáveis**). Nenhuma ocorrência suspeita listada abaixo foi alterada nesta branch para manter o escopo travado; devem ser endereçadas em sprint dedicada de confiabilidade/outbox.

| Arquivo:Linha | O que é engolido | Classificação | Justificativa |
| --- | --- | --- | --- |
| `app/lib/features/body/presentation/providers/weight_providers.dart:36` | Erro ao montar `weightRepositoryProvider` | **Aceitável** | DI nullable intencional para testes sem Supabase configurado. |
| `app/lib/features/exercise_library/data/datasources/exercise_local_datasource.dart:60` | Erro de parse JSON de item individual do catálogo local | **Aceitável** | Cache reconstruível do catálogo de exercícios; ignora item corrompido sem derrubar toda a lista. |
| `app/lib/features/exercise_library/data/datasources/exercise_local_datasource.dart:64` | Erro ao ler/decodificar lista cacheada de exercícios | **Aceitável** | Cache reconstruível a partir do servidor; retorna `[]`. |
| `app/lib/features/exercise_library/data/repositories/exercise_repository_impl.dart:42` | Erro ao checar `_networkInfo.isConnected` | **Aceitável** | Verificação best-effort de conectividade com fallback seguro para fluxo padrão. |
| `app/lib/features/history/data/repositories/history_repository_impl.dart:46` | Erro ao checar `_networkInfo.isConnected` | **Aceitável** | Verificação best-effort de conectividade. |
| `app/lib/features/nutrition/data/repositories/nutrition_repository_impl.dart:30` | `SocketException` capturada por tipo e convertida em `NetworkFailure` | **Aceitável** | Tradução tipada preservando `stackTrace` no `Err(NetworkFailure(...))`. |
| `app/lib/features/nutrition/data/repositories/nutrition_repository_impl.dart:32` | Exceção genérica em `_guard` convertida em `UnexpectedFailure` fixa | **Suspeito** | Descarta a exceção original sem `appErrorLogger`, dificultando diagnóstico em produção. |
| `app/lib/features/profile/data/datasources/profile_remote_datasource.dart:85` | Falha ao gerar URL assinada do avatar no Storage | **Aceitável** | Fallback documentado para URL pública/armazenada em cache. |
| `app/lib/features/profile/data/datasources/profile_remote_datasource.dart:122` | Erro ao consultar `user_profiles` em `fetchProfile()` | **Suspeito** | Transforma falha de rede/RLS/schema em `row = null` silenciosamente, ocultando divergência entre servidor e prefs locais. |
| `app/lib/features/profile/data/datasources/profile_remote_datasource.dart:193` | Erro ao apagar arquivo antigo do avatar no Storage durante upload | **Aceitável** | Limpeza best-effort de arquivo obsoleto após upload do novo avatar já concluído. |
| `app/lib/features/profile/data/datasources/profile_remote_datasource.dart:219` | Erro ao espelhar avatar em `user_profiles` após `auth.updateUser` | **Aceitável** | `auth.userMetadata` é a fonte de verdade exclusiva lida pela UI; espelho best-effort. |
| `app/lib/features/profile/presentation/providers/profile_providers.dart:14` | Erro ao acessar `Supabase.instance.client` no provider | **Aceitável** | DI nullable quando Supabase não está inicializado. |
| `app/lib/features/profile/presentation/providers/profile_providers.dart:91` | Erro em `ProfileController.loadProfile()` | **Suspeito** | Apenas limpa `isLoading` sem registrar erro ou sinalizar falha de carga do perfil remoto. |
| `app/lib/features/profile/presentation/providers/profile_providers.dart:191` | Erro em `ProfileController.syncSettingsToRemote()` | **Suspeito** | Engole inclusive falhas de `auth.updateUser` (displayName) sem logar nem enfileirar re-sincronização. |
| `app/lib/features/progression/data/repositories/progression_repository_impl.dart:40` | Erro ao checar `_networkInfo.isConnected` | **Aceitável** | Verificação best-effort de conectividade. |
| `app/lib/features/settings/presentation/providers/settings_providers.dart:397` | Erro ao decodificar JSON de `UserSettingsState` nas `SharedPreferences` | **Suspeito** | Retorna `const UserSettingsState()` silenciosamente em erro de parse, podendo sobrescrever configurações salvas do usuário. |
| `app/lib/features/training/data/datasources/ai_workout_remote_datasource.dart:53` | Erro ao acessar `Supabase.instance.client` | **Aceitável** | Traduz imediatamente em `AiWorkoutException` em PT-BR com código `network`. |
| `app/lib/features/training/data/datasources/ai_workout_remote_datasource.dart:147` | Erro ao decodificar JSON opcional em `FunctionException.details` | **Aceitável** | Parser opcional para enriquecer mensagem de erro HTTP. |
| `app/lib/features/training/data/datasources/training_local_datasource.dart:47` | Erro ao decodificar mapa inteiro de planos cacheados (`SharedPreferences`) | **Suspeito** | Descarta todos os planos locais retornando `{}` sem log. |
| `app/lib/features/training/data/datasources/training_local_datasource.dart:99` | Erro ao desserializar `TrainingPlanModel.fromJson` em `getPlans()` | **Suspeito** | Ignora silenciosamente planos locais que falhem no parse sem diagnóstico. |
| `app/lib/features/training/data/datasources/training_local_datasource.dart:125` | Erro ao desserializar plano específico em `getPlanById()` | **Suspeito** | Retorna `null` silenciosamente sem registrar corrupção/schema drift. |
| `app/lib/features/training/data/repositories/training_repository_impl.dart:44` | Erro ao checar `_networkInfo.isConnected` | **Aceitável** | Verificação best-effort de conectividade. |
| `app/lib/features/training/presentation/providers/workout_queue_provider.dart:55` | Erro ao ler ordem customizada da fila rotativa nas prefs | **Aceitável** | Preferência de ordenação de UI; fallback seguro para ordem padrão do plano (`{}`). |
| `app/lib/features/weekly_comparison/data/datasources/weekly_comparison_local_datasource.dart` | Parse por item em `getAllCardioLogs()` / `getRecentWeeklySnapshots()` | **Resolvido** | Um registro corrompido agora é ignorado individualmente sem descartar os demais. |
| `app/lib/features/workout_session/data/datasources/session_local_datasource.dart` | Parse por item em `getPendingOps()` e proteção contra eviction | **Resolvido** | Cada op é desserializada isoladamente e sessões ativas/pendentes nunca são removidas pelo limite de 20 sessões. |

## 15. [Resolvido — Banco de Dados] Schema drift entre `supabase/migrations/` e o banco de produção

- **Causa raiz:** O projeto Supabase de produção (`LIFTR`, `keqlezlqyxdygiqulgau`) foi inicializado com a migração remota `20240115000000_initial_schema` (fora do repositório), enquanto `supabase/migrations/` no Git começava por `20261103000001_schema_inicial.sql` (esquema PT-BR do WhatsApp — **não aplicado em produção**) seguido por `20261121000001_flutter_app_schema.sql` (`CREATE TABLE IF NOT EXISTS`).
- **Diferenças reais reconciliadas em `supabase/migrations/20261127000002_reconcile_production_schema_drift.sql` (versão `20261127061657` em produção):**
  1. **3 tabelas ausentes no Git:** `public.custom_measurements`, `public.exercise_performances` e `public.set_performances`, com PKs, FKs, índices, `CHECK` e políticas RLS correspondentes.
  2. **7 enums Postgres em `public`:** `execution_quality`, `goal_category`, `goal_status`, `meal_type`, `mood_type`, `session_status` e `set_type` (além da conversão das colunas em bancos criados do zero).
  3. **Colunas & constraints faltantes:** em `user_profiles` (`date_of_birth`, `gender`, `height_cm`, `preferred_weight_unit`, `preferred_measurement_unit`, `timezone` e 3 `CHECK`s) e em `workout_sessions` (`training_plan_id`, `duration_minutes`, `overall_difficulty`, `overall_notes` e `workout_sessions_overall_difficulty_check`).
  4. **Função e triggers:** `public.update_updated_at_column()` (`SET search_path = public`) e `11` triggers `set_updated_at` (`BEFORE UPDATE`).
  5. **14 índices ausentes, bucket & Storage RLS, nulabilidade/defaults:** índices GIN em português (`exercises.name`, `foods.name`), B-tree/parciais (`idx_goals_active`, `idx_sessions_*`, etc.), bucket `progress-photos` (`public = false`, `5 MiB`, 3 políticas `storage.objects`) e alinhamento de nulabilidade/defaults com produção.
- **Verificação realizada:** replay completo do zero em Postgres 17 (Docker `public.ecr.aws/supabase/postgres:17.6.1.141`) aplicando todas as migrações em sequência e uma segunda execução validando idempotência (`0` tabelas/constraints/índices/triggers faltantes nas 24 tabelas de produção), seguido por `apply_migration` em produção com `0` novos alertas no Security Advisor.
- **Observação:** `20261103000001_schema_inicial.sql` permanece em `supabase/migrations/` aguardando a decisão de unificação da Seção 10.
