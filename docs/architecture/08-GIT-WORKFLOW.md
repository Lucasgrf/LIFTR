# Fluxo de Versionamento e Git Workflow (GitHub Flow)

Este documento estabelece o fluxo de trabalho Git oficial do projeto **LIFTR (Personal Fitness OS)**.

O repositório adota o **GitHub Flow**: simples, direto e com a branch `main` sempre estável e pronta para release.

> **Regra obrigatória:** **nunca faça commit direto na `main`.** Toda alteração (código, documentação, testes ou configuração) deve passar por uma branch dedicada e um **Pull Request** revisado com CI verde.

---

## 1. Estrutura de Branches

```text
main (sempre estável / pronta para release)
  ▲
  │ (Pull Request + revisão + CI verde)
feat/* | fix/* | docs/* | refactor/* | chore/*
```

| Branch | Propósito | Origem | Destino (Merge via PR) |
| :--- | :--- | :--- | :--- |
| `main` | Código estável e publicável. Merges que alteram `app/**` disparam a release automática do APK assinado. | — | — |
| `feat/<nome>` | Nova funcionalidade ou melhoria de produto. | `main` | `main` |
| `fix/<nome>` | Correção de bug ou regressão. | `main` | `main` |
| `docs/<nome>` | Alterações exclusivamente em documentação. | `main` | `main` |
| `refactor/<nome>` | Refatoração sem mudança de comportamento. | `main` | `main` |
| `chore/<nome>` | Manutenção de CI, dependências, scripts ou configs. | `main` | `main` |

*(Branches de trabalho são curtas e removidas após o merge na `main`. Não utilizamos mais a branch `develop` do Git Flow.)*

---

## 2. Ciclo de Vida de uma Mudança (GitHub Flow)

```mermaid
flowchart LR
    A["main (atualizada)"] --> B["git checkout -b feat/nome"]
    B --> C["Commits atômicos (Conventional Commits)"]
    C --> D["Verificação local (analyze + test)"]
    D --> E["Push + Pull Request -> main"]
    E --> F["Code Review + CI verde"]
    F --> G["Merge na main + delete branch"]
    G --> H["Release APK automática (se app/** mudou)"]
```

### Passo a passo obrigatório

1. **Atualizar a `main`:**
   ```bash
   git checkout main
   git pull origin main
   ```

2. **Criar uma branch curta a partir da `main`:**
   ```bash
   git checkout -b <tipo>/<nome-curto>
   ```

3. **Desenvolver com commits atômicos (Conventional Commits):**
   - Um commit por objetivo técnico claro.
   - Mensagens objetivas em minúsculas com escopo opcional.

4. **Verificar localmente antes de abrir o PR:**
   - Alterações em `app/`: `flutter analyze --no-fatal-infos --no-fatal-warnings` e `flutter test`.
   - Alterações em `supabase/functions/`: `deno lint`, `deno task check` e `deno test --allow-read --allow-env supabase/functions`.

5. **Abrir Pull Request apontando para `main`:**
   ```bash
   git push -u origin <tipo>/<nome-curto>
   gh pr create --base main --head <tipo>/<nome-curto> --title "<tipo>(<escopo>): <título>" --body "<resumo e verificação>"
   ```

6. **Revisão e CI:**
   - Aguardar todos os checks do GitHub Actions (`Flutter Analyze & Test`, `Deno Lint, Typecheck & Tests` e preview Vercel quando aplicável) ficarem verdes.
   - Fazer code review e resolver todos os apontamentos bloqueantes (e não-bloqueantes relevantes).

7. **Merge na `main` e limpeza:**
   ```bash
   gh pr merge <numero> --merge --delete-branch
   git checkout main
   git pull origin main
   ```

8. **Versionamento e Release:**
   - Toda mudança de versão segue o **SemVer 2.0.0** em [`docs/VERSIONING.md`](../VERSIONING.md) e o planejamento em [`docs/ROADMAP.md`](../ROADMAP.md).
   - Quando um merge na `main` inclui alterações em `app/**`, o workflow [`.github/workflows/release-apk.yml`](../../.github/workflows/release-apk.yml) gera e publica automaticamente o APK assinado `arm64` + SHA-256 nas GitHub Releases usando a versão de `app/pubspec.yaml`.

---

## 3. Padrão de Commits (Conventional Commits)

Formato: `<tipo>(<escopo opcional>): <descrição em minúsculas>`

### Tipos permitidos
- **`feat`**: Nova funcionalidade de produto ou arquitetura.
- **`fix`**: Correção de bug.
- **`docs`**: Alterações exclusivamente em documentação.
- **`style`**: Formatação de código sem alteração lógica.
- **`refactor`**: Refatoração de código sem mudar comportamento.
- **`test`**: Adição ou correção de testes.
- **`chore`**: Atualização de build, dependências, scripts ou configs.

### Exemplos
- `feat(session): add pinned exercise notes inside active workout card`
- `fix(session): prevent overflow on narrow viewports with large text scale`
- `docs(governance): document SemVer policy and GitHub Flow workflow`
- `test(progression): cover 1x ceiling hit rule`
