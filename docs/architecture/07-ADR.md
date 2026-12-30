# LIFTR — Architecture Decision Records (ADR)

Registro histórico e vigente das decisões arquiteturais do **LIFTR** (*Personal Fitness OS*).

---

## ADR-001: Flutter como framework mobile
**Status:** ✅ Aceito · **Data:** 2024-01-15  
Flutter escolhido para codebase único (Android `arm64` + Demo Web na Vercel), design system customizável e SDK oficial do Supabase.

## ADR-002: Supabase como backend
**Status:** ✅ Aceito · **Data:** 2024-01-15  
PostgreSQL gerenciado com Row Level Security (RLS), Auth multi-conta, Storage e Edge Functions Deno dentro do free tier.

## ADR-003: Clean Architecture feature-first
**Status:** ✅ Aceito · **Data:** 2024-01-15  
Módulos autocontidos em `app/lib/features/<feature>/` com camadas `domain` (Dart puro), `data` e `presentation`.

## ADR-004: Riverpod para state management
**Status:** ✅ Aceito (atualizado em `v1.0.0`) · **Data:** 2024-01-15  
Riverpod compile-safe e testável via override de providers. **Nota:** o projeto utiliza providers manuais com `flutter_riverpod` (sem `riverpod_generator` / `build_runner`), mantendo o build enxuto e rápido.

## ADR-005: Tratamento explícito de erros
**Status:** ✅ Aceito · **Data:** 2024-01-15  
Tratamento tipado de falhas e mensagens amigáveis em PT-BR (`user_facing_message.dart`) sem depender de pacotes funcionais pesados.

## ADR-006: Dark mode e identidade LIFTR v3
**Status:** ✅ Aceito (atualizado em `v1.0.0`) · **Data:** 2024-01-15  
Tema noite azul (`#151A2E` / `#1F2640`) e tema claro papel (`#F4F5F0` / `#E7E9E2`) com fichas coloridas, tinta azul (`#1C3FAA` / `#8FA8FF`), carimbo `FEITO` e **Familjen Grotesk** tabular. Ver [`docs/design.md`](../design.md).

## ADR-007: Histórico preservado (append-only)
**Status:** ✅ Aceito · **Data:** 2024-01-15  
Performances e histórico são preservados para alimentar gráficos, PRs, mapa muscular, detecção de platô e **LIFTR Recap**.

## ADR-008: Motor de progressão determinístico
**Status:** ✅ Aceito · **Data:** 2024-01-15  
Progressão dupla (`1×` no topo da faixa), detecção de PRs e sugestões de platô/deload são 100% determinísticos no domínio. IA (Gemini) atua apenas como gerador opcional de fichas sobre o catálogo real (`exercises`).

## ADR-009: Estratégia offline-first com `SharedPreferences` + Outbox
**Status:** 🔄 Atualizado (substitui proposta inicial com Drift/SQLite) · **Data:** 2026-12-09  
**Contexto:** Para simplicidade de manutenção, compatibilidade com Web (`DEMO_MODE=true`) e zero overhead de codegen, o app substituiu o plano inicial de SQLite/Drift por caches e filas `outbox` em `SharedPreferences`, isolados por `activeUserIdProvider`, com auto-sync e exportação JSON completa.

## ADR-010: Monorepo com cliente Flutter em `app/`
**Status:** ✅ Aceito (atualizado) · **Data:** 2024-01-15  
Monorepo único contendo `app/` (Flutter + Kotlin), `supabase/` (migrations + Edge Function Deno), `docs/`, `.github/workflows/` e `vercel.json`.

---

## ADR-011: Distribuição direta Android via GitHub Releases (sem Play Store)
**Status:** ✅ Aceito · **Data:** 2026-12-12  
**Contexto:** O app é distribuído diretamente para uso pessoal/próximo sem custos ou restrições da Google Play Store.  
**Decisão:**
- `.github/workflows/release-apk.yml` assina o APK `arm64`, calcula o SHA-256 e publica automaticamente em GitHub Releases ao mesclar alterações de `app/**` na `main`.
- `AppUpdateService` verifica a última release, valida o checksum SHA-256 e instala via `FileProvider` (`MethodChannel` `app_updater`).
- *(Caso o app venha a ir para a Play Store no futuro, `REQUEST_INSTALL_PACKAGES` e o updater próprio deverão ser isolados por flavor — registrado em [`docs/design/technical-debt.md`](../design/technical-debt.md).)*

## ADR-012: SemVer 2.0.0 & GitHub Flow obrigatórios
**Status:** ✅ Aceito · **Data:** 2026-12-29 (PR [#56](https://github.com/Lucasgrf/LIFTR/pull/56))  
**Decisão:**
- Versionamento estrito **SemVer 2.0.0** ([`docs/VERSIONING.md`](../VERSIONING.md)): `1.9.0` → `1.10.0`; `2.0.0` reservado para virada de geração/quebra real.
- Fluxo **GitHub Flow** obrigatório ([`docs/architecture/08-GIT-WORKFLOW.md`](08-GIT-WORKFLOW.md)): nunca commitar direto na `main`; sempre branch curta → PR → code review → CI verde → merge com exclusão da branch.

## ADR-013: Extensões `1.x` sem migração de banco e `MethodChannel`s nativos enxutos
**Status:** ✅ Aceito · **Data:** 2026-12-30  
**Contexto:** As releases `v1.3.0`–`v1.7.0` adicionaram Falha (`F`), Myo-Reps, carga unilateral, bi-sets, notificação interativa de descanso, medidas corporais e compartilhamento de imagem PNG do Recap.  
**Decisão:**
- Para manter o ciclo `1.x` incremental, reversível e compatível com clientes/caches existentes, metadados extras foram persistidos com marcadores compatíveis (`__FAIL__:1`, `__SS__:<group>`) e chaves `SharedPreferences` por usuário (`liftr_unilateral_per_side_ids_$userId`, `liftr_body_measurements_$userId`) — zero migrações SQL necessárias.
- Para recursos Android (alarme interativo na tela de bloqueio, `FLAG_KEEP_SCREEN_ON`, instalação de APK e share sheet PNG via `FileProvider`), optou-se por `MethodChannel`s Kotlin diretos em `MainActivity.kt` e `RestTimerAlarmReceiver.kt`, evitando inflar `pubspec.yaml` com plugins externos pesados.
- **Consequência:** builds rápidos, menor superfície de quebra e segurança explícita (`canonicalFile` + `ClipData.newUri` + `FLAG_GRANT_READ_URI_PERMISSION`). Se no futuro for exigida sincronização multi-dispositivo desses campos, eles poderão ser promovidos para colunas Postgres em uma release `1.x` ou `2.0.0`.
