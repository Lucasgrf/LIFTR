# Política de Versionamento — LIFTR (SemVer)

O **LIFTR** adota o **Semantic Versioning 2.0.0** (**SemVer**): `MAJOR.MINOR.PATCH` (+ `build` do Android em `app/pubspec.yaml`).

> **Regra de ouro:** os números **não são decimais**. Cada segmento é um contador inteiro independente — depois da `1.9.0` vem **`1.10.0`**, nunca `2.0.0`.

---

## 1. Critérios de Incremento

| Segmento | Exemplo | Quando subir |
| :--- | :--- | :--- |
| **`PATCH` (`Z`)** | `1.1.0` → `1.1.1` | Correções de bugs, ajustes visuais/copy, estabilidade ou hotfixes que **não** adicionam funcionalidades novas. |
| **`MINOR` (`Y`)** | `1.1.0` → `1.2.0`<br>`1.9.0` → `1.10.0` | Novas funcionalidades, telas, melhorias de UX ou refatorações incrementais **compatíveis** com o uso e dados atuais do usuário. |
| **`MAJOR` (`X`)** | `1.7.0` → `2.0.0` | **Mudança de geração** do produto ou quebra de compatibilidade — **nunca** por "acabarem os números" ou por uma única feature isolada. |

### O que justifica uma `MAJOR` (`2.0.0`) no LIFTR
- Quebra de compatibilidade no esquema de dados/cache offline/API que exige migração estrutural ou invalida versões antigas do app.
- Redesign completo da experiência principal ou da navegação.
- Mudança de patamar/pilar do produto (ex.: camada social/comunidade completa, modo coach multi-aluno ou ecossistema nativo com smartwatch).

### O que **não** justifica `2.0.0`
- Adicionar uma ou duas features grandes (ex.: mapa corporal, bi-sets ou retrospectiva anual).
- Chegar em `1.9.0` (a próxima continua sendo `1.10.0`).
- Volume de commits acumulados em uma release incremental.

---

## 2. Como o Versionamento Funciona no Repositório

1. **Fonte da verdade:** `version: MAJOR.MINOR.PATCH+BUILD` em [`app/pubspec.yaml`](../app/pubspec.yaml).
2. **Release automática (Android):** ao mesclar mudanças de `app/**` na `main`, o workflow [`.github/workflows/release-apk.yml`](../.github/workflows/release-apk.yml):
   - Extrai `VERSION_NAME` (`MAJOR.MINOR.PATCH`) de `app/pubspec.yaml`.
   - Calcula `BUILD_NUMBER = 100 + GITHUB_RUN_NUMBER`.
   - Publica a tag e GitHub Release no formato `v<MAJOR>.<MINOR>.<PATCH>-build.<BUILD_NUMBER>` (ex.: `v1.1.0-build.123`).
   - Gera o APK assinado `arm64` + checksum SHA-256 consumidos pelo updater interno (`AppUpdateService`).
   - *(O LIFTR **não** é distribuído pela Play Store.)*
3. **Alinhamento de PRs:** cada release `MINOR` deve ter escopo enxuto e focado para ser fácil de revisar, testar na academia e reverter se necessário.

---

## 3. Checklist Antes de Publicar uma Nova Versão

- [ ] Trabalhar em branch curta criada da `main` e abrir PR (nunca commit direto na `main`), conforme [`docs/architecture/08-GIT-WORKFLOW.md`](architecture/08-GIT-WORKFLOW.md).
- [ ] Classificar a mudança corretamente como `PATCH`, `MINOR` ou `MAJOR` segundo esta política.
- [ ] Atualizar `version:` em `app/pubspec.yaml` (e `CHANGELOG`/notas do PR se aplicável).
- [ ] Atualizar o status correspondente em [`docs/ROADMAP.md`](ROADMAP.md).
- [ ] Rodar `flutter analyze --no-fatal-infos --no-fatal-warnings` e `flutter test` (e checks Deno se `supabase/functions/` foi alterado).
- [ ] Validar os checks verdes no PR antes do merge em `main`.
