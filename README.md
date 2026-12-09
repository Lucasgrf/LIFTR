# LIFTR — Diário de Treino Offline-First

> **Abra o app, veja o próximo treino da fila, registre suas séries (com timer de descanso e suporte offline) e acompanhe sua progressão.**

App pessoal/familiar em Flutter + Supabase focado no ciclo central: **treino → registro → progressão e comparações**, com gerador opcional de fichas por IA (Gemini) via Edge Function.

---

## Arquitetura

- **`app/`** — Cliente Flutter (Riverpod, GoRouter, cache local e outbox em `SharedPreferences`, motor determinístico de dupla progressão, gráficos de carga/peso/consistência, comparação semanal e autoatualizador de APK via GitHub Releases).
- **`supabase/migrations/`** — Schema Postgres + RLS multi-usuário (isolado por conta via Supabase Auth).
- **`supabase/functions/generate-workout-plan/`** — Edge Function Deno que monta fichas de treino com Gemini restritas ao catálogo real de exercícios (`exercises`).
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

### 2. Edge Function (`supabase/functions/generate-workout-plan/`)

```bash
deno lint
deno task check
deno test --allow-read --allow-env supabase/functions
```
