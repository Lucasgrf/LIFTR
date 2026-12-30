# LIFTR — Project Overview (`v1.7.0`)

## Visão

O **LIFTR** (*Personal Fitness OS*) é um diário de treino **offline-first** que centraliza, em uma única aplicação, tudo o que o usuário precisa para executar e evoluir na academia: fila rotativa de treinos, registro rápido de séries, descanso na tela de bloqueio, dupla progressão, recordes pessoais (PRs), bi-sets, mapa corporal anatômico, detecção de platô/deload, peso e medidas corporais, além do **LIFTR Recap** anual e mensal.

Não é uma planilha disfarçada. É uma **ferramenta rápida de bolso** desenhada para uso real durante o treino — com IA opcional (Gemini) apenas para montar fichas a partir do catálogo real de exercícios.

---

## Problema

Planilhas manuais, apps poluídos e anotações soltas criam atrito durante a sessão de treino. Falta uma experiência leve, legível, que funcione mesmo sem internet na academia e que transforme cada série registrada em orientação objetiva de progressão.

## Solução

Um app Flutter mobile-first (com Demo Web estática na Vercel) que:

1. **Mostra o próximo treino da fila** — sem punir dias pulados ou exigir calendário rígido.
2. **Registra tudo com o mínimo de toques** — cargas, reps, séries temporizadas, `AQ` automático, Falha (`F`), Myo-Reps, carga unilateral, bi-sets e notas fixas da máquina.
3. **Controla o descanso sem desbloquear o celular** — notificação interativa Android (`+15s` / `Pular`), som, vibração e tela acesa opcionais.
4. **Sugere progressão, PRs e deload de forma determinística** — regras transparentes no domínio, nunca caixa-preta de IA.
5. **Mostra o impacto real no corpo** — mapa anatômico vetorial offline (dia, semana `MEV`–`MRV`, mês) + peso e medidas corporais.
6. **Celebra a consistência** — **LIFTR Recap** Stories 9:16 com exportação PNG em 1 toque.

---

## Princípios de Design

| # | Princípio | Descrição |
|---|-----------|-----------|
| 1 | **Simplicidade** | Cada tela resolve um problema claro, sem excesso de ruído |
| 2 | **Consistência** | Identidade visual LIFTR v3 (papel, tinta azul, carimbo `FEITO`, Familjen Grotesk) |
| 3 | **Offline-first** | Funciona sem rede na academia via cache local + outbox isolado por conta |
| 4 | **Histórico primeiro** | Dados preservados para evolução de cargas, PRs, mapa muscular e Recap |
| 5 | **Mobile-first & Acessível** | Alvos `>= 48dp`, semântica explícita e suporte a `320dp` com fonte ampliada |
| 6 | **Regras explícitas** | Motor de progressão, PRs e platô/deload determinísticos e testados |
| 7 | **Modularidade** | Clean Architecture feature-first com domínio puro |
| 8 | **Evolução incremental** | Releases `1.x` enxutas seguindo SemVer 2.0.0 e GitHub Flow |

---

## Público-alvo

- **Principal:** uso pessoal / familiar multi-conta (Supabase Auth + RLS), com distribuição direta de APK Android assinado via GitHub Releases (sem Play Store).
- **Demo aberta:** [liftr-demo.vercel.app](https://liftr-demo.vercel.app) (`DEMO_MODE=true`, dados 100% locais no navegador).

---

## Módulos do Sistema

| Módulo | Descrição | Status |
|--------|-----------|--------|
| Dashboard (`Hoje`) | Próximo treino da fila, carrossel rotativo e resumo do dia | ✅ `v1.0.0` |
| Treinos (`training`) | Programas, fichas, fila rotativa, sync pós-treino e gerador IA (Gemini) | ✅ `v1.0.0`–`v1.2.0` |
| Sessão de Treino (`workout_session`) | Séries, timer isométrico, `AQ`, notas fixas, reordenação, bi-sets, Falha (`F`), Myo-Reps, carga unilateral e descanso Android na tela de bloqueio | ✅ `v1.0.0`–`v1.4.0` |
| Biblioteca de Exercícios (`exercise_library`) | Catálogo curado com GIFs/previews locais e troca rápida por músculo | ✅ `v1.0.0`–`v1.1.0` |
| Progressão (`progression`) | Dupla progressão `1×`, banner `↑ +X kg`, PRs ao vivo, platô e deload | ✅ `v1.0.0`–`v1.6.0` |
| Corpo (`body`) | Peso corporal com faixa da meta + medidas corporais (cintura, braço, peito, coxa) | ✅ `v1.0.0` / `v1.6.0` |
| Histórico & Mapa Muscular (`history`) | Exercícios, peso, consistência, treinos e mapa corporal anatômico vetorial (dia/semana/mês) | ✅ `v1.0.0` / `v1.5.0` |
| LIFTR Recap (`history`) | Retrospectiva anual e mensal estilo Stories 9:16 com exportação PNG | ✅ `v1.7.0` |
| Comparação Semanal (`weekly_comparison`) | Comparativo semana a semana e registro de cardio | ✅ `v1.0.0` |
| Perfil & Configurações (`profile`, `settings`, `onboarding`, `auth`) | Multi-conta Supabase, backup JSON, controles nativos e updater interno SHA-256 | ✅ `v1.0.0`–`v1.1.0` |
| WhatsApp Coach / Diário Nutricional | Fora do escopo vigente do produto (decisão registrada em `docs/design/technical-debt.md`) | — Encerrado |

---

## Ciclo Entregue e Próximos Passos

O ciclo **`1.x` (`v1.0.0` → `v1.7.0`) está concluído**. Consulte:
- [`CHANGELOG.md`](../CHANGELOG.md) para o histórico detalhado por versão.
- [`docs/ROADMAP.md`](ROADMAP.md) para candidatos pós-`v1.7.0` e critérios de uma eventual `v2.0.0`.
- [`docs/VERSIONING.md`](VERSIONING.md) para a política SemVer 2.0.0.
