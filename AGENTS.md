# AGENTS.md — Instruções de Engenharia para Agentes de Código (LIFTR)

Este arquivo orienta qualquer agente ou colaborador de IA que atue neste repositório.

## 1. Estrutura do Repositório

- `app/` — Aplicativo mobile Flutter (`v1.7.0`, Riverpod, GoRouter, cache local + outbox em `SharedPreferences`, motor determinístico de dupla progressão, mapa corporal, LIFTR Recap e 4 canais nativos Android em `MainActivity.kt`: `app_updater`, `rest_timer_alert`, `device_keep_awake` e `share`).
- `supabase/migrations/` — Migrações Postgres + RLS (uso pessoal/familiar multi-conta via Supabase Auth).
- `supabase/functions/generate-workout-plan/` — Edge Function Deno para geração de planos de treino com Gemini grounded no catálogo `exercises`.
- `CHANGELOG.md` — Histórico detalhado de versões publicadas ([`CHANGELOG.md`](CHANGELOG.md)).
- `docs/` — Documentação de referência, Design System em `docs/design/`, política de versionamento SemVer em [`docs/VERSIONING.md`](docs/VERSIONING.md), roadmap em [`docs/ROADMAP.md`](docs/ROADMAP.md) e fluxo Git em [`docs/architecture/08-GIT-WORKFLOW.md`](docs/architecture/08-GIT-WORKFLOW.md).

---

## 2. Mandato Obrigatório para Frontend (`app/lib/**`)

**Antes de criar ou editar qualquer tela, widget, tema ou asset em `app/`**, leia obrigatoriamente:
1. [`docs/design.md`](docs/design.md) — direção visual vigente e plano tela a tela.
2. [`docs/design/brand-guide.md`](docs/design/brand-guide.md) — marca, cores, tipografia, formas e componentes.
3. [`docs/design/anti-ai-slop-playbook.md`](docs/design/anti-ai-slop-playbook.md) — práticas de composição, craft, acessibilidade e revisão.
4. [`docs/design/design-qa-checklist.md`](docs/design/design-qa-checklist.md) — Design Critique, estados e Hard Finish Gate.

### Guardrails Inegociáveis de UI
- **Cores:** Papel `#F4F5F0`, superfícies `#E7E9E2`, noite azul `#151A2E`/`#1F2640`, tintas grafite `#17191E`, caneta `#1C3FAA` e carimbo `#B8281F` (variantes noite documentadas em `docs/design.md`). Cartões coloridos identificam fichas e nunca status. Conferir contraste WCAG AA de cada combinação.
- **Superfícies & Geometria:** Fichas chapadas, pauta e divisores discretos; evitar cardite, textura literal de papel, sombra pesada, glow neon, gradiente decorativo e ícones rotacionados sem função. Raios de referência `6 / 12 / 20`.
- **Tipografia:** Usar **Familjen Grotesk** com `FontFeature.tabularFigures()` em números comparáveis/mutáveis. Manter a marca `liftr` em minúsculas.
- **Separação de Camadas:** Widgets em `app/lib/core/widgets/` nunca devem importar arquivos ou entidades de `app/lib/features/**`.
- **Motion & Acessibilidade:** Toda animação respeita `MediaQuery.disableAnimationsOf(context)`. Registro de série/stepper é imediato. Todo controle interativo deve ter alvo `>= 48x48dp`, `Semantics` explícito e suportar viewport `320px` + `textScaler 1.3x` (e `2.0x` em telas críticas) sem overflow.
- **Resiliência & Multi-Conta:** Toda alteração de estado de rede ou persistência na sessão deve preservar o modo offline-first (`SessionLocalDataSource` / `OfflineBannerWidget`), o isolamento de cache por `activeUserIdProvider` e impedir duplo registro acidental.

---

## 3. Fluxo Git & Versionamento (Obrigatório)

- **GitHub Flow (sem commit direto na `main`):** toda alteração (código, docs ou config) deve ser feita em uma branch curta criada a partir da `main` e integrada via **Pull Request** com revisão e CI verde. Consulte [`docs/architecture/08-GIT-WORKFLOW.md`](docs/architecture/08-GIT-WORKFLOW.md).
- **Atenção ao gatilho de release APK:** merges na `main` que alteram `app/**` disparam `.github/workflows/release-apk.yml`. Não altere arquivos em `app/` em PRs puramente de documentação.
- **SemVer 2.0.0:** siga estritamente [`docs/VERSIONING.md`](docs/VERSIONING.md) ao incrementar versões em `app/pubspec.yaml` (depois de `1.9.0` vem `1.10.0`; `2.0.0` só para mudança de geração/quebra real).
- **Roadmap & Changelog:** atualize [`docs/ROADMAP.md`](docs/ROADMAP.md) e [`CHANGELOG.md`](CHANGELOG.md) a cada nova release.

---

## 4. Verificação Padrão Antes de Concluir Qualquer Tarefa

### Alterações no Flutter (`app/`)
```bash
cd app
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
```

### Alterações na Edge Function (`supabase/functions/`)
```bash
deno lint
deno task check
deno test --allow-read --allow-env supabase/functions
```
