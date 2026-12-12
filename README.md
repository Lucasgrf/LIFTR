# LIFTR — Diário de Treino Offline-First (`v1.0.0`)

> **Abra o app, veja o próximo treino da fila, registre suas séries (com timer de descanso e suporte offline) e acompanhe sua progressão.**

App open-source em Flutter + Supabase focado no ciclo central: **treino → registro → progressão e comparações**, com gerador opcional de fichas por IA (Gemini) via Edge Function.

---

## Release `v1.0.0` (Android APK) & Demo Web (Vercel)

- **Android APK (`v1.0.0`):** publicado automaticamente via [GitHub Releases](https://github.com/Lucasgrf/LIFTR/releases) (`.github/workflows/release-apk.yml`) com assinatura arm64 e autoatualizador embutido no app.
- **Demo Web (Vercel):** [liftr-demo.vercel.app](https://liftr-demo.vercel.app)
  - **Dados 100% locais no navegador:** a demo roda com `--dart-define=DEMO_MODE=true`, pula a tela de login com um perfil pré-carregado (*Atleta Demo — Hipertrofia*), salva fichas, sessões, cargas e peso apenas no `SharedPreferences` do navegador e oferece o botão **Resetar** no topo para restaurar os dados iniciais. Nenhuma leitura ou escrita pessoal vai para o banco de produção.
  - **IA real na demo:** o assistente **Montar programa com IA** chama a Edge Function `generate-workout-plan` no Supabase (com rate limit de 5 gerações/hora por IP e catálogo público base) e salva o programa gerado localmente para você abrir e testar na hora.

<p align="center">
  <img src="docs/images/demo-home.png" alt="LIFTR Demo Web — Tela Hoje" width="320" />
</p>

---

## Arquitetura

- **`app/`** — Cliente Flutter (Riverpod, GoRouter, cache local e outbox em `SharedPreferences`, motor determinístico de dupla progressão, gráficos de carga/peso/consistência, comparação semanal e autoatualizador de APK via GitHub Releases).
- **`supabase/migrations/`** — Schema Postgres + RLS multi-usuário (isolado por conta via Supabase Auth).
- **`supabase/functions/generate-workout-plan/`** — Edge Function Deno que monta fichas de treino com Gemini restritas ao catálogo real de exercícios (`exercises`), com suporte seguro a `x-liftr-demo: true` e rate limit por IP.
- **`docs/design/`** — Identidade visual LIFTR v3 e referências de UI.

---

## Como rodar

### 1. App Flutter (`app/`)

```bash
cd app
flutter pub get

# Análise estática e testes
flutter analyze --no-fatal-infos --no-fatal-warnings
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
