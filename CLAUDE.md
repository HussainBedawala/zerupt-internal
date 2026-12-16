# Zerupt - Master Project Configuration

The world's first agentic AI retail ERP. Signup to live with real data in under 2 hours. MENA, Southeast Asia, India. Live in production with real tenants: treat prod data as real money.

- **Website:** zerupt.com · **App:** app.zerupt.com · **Linear:** Zerupt (Development, Marketing) · **Socials:** @hussainbuildswithai (personal), @zerupt.erp (company)
- Never write launch dates, customer counts or other status that goes stale into docs. Status lives in Linear and git.

## Where things live (each convention in exactly ONE file)

| File | Owns |
|---|---|
| this file | identity, agent policy, How We Build, test-running rules, repos, stack, cross-cutting gotchas, perf budget |
| `erp/CLAUDE.md` | deploy config, repo tooling (hooks, lint-staged) |
| `erp/apps/web/CLAUDE.md` | web architecture, web gotchas, guard-test index, reload/version system |
| `erp/apps/api/CLAUDE.md` | API architecture, per-tenant migration pipeline, outbox/queues, Nest/DI/auth lessons |
| `erp/packages/db/CLAUDE.md` | Drizzle commands, migration rules, provisioning snapshot, tenant schema lessons |
| `erp/packages/db-admin/CLAUDE.md` | admin schema, cells, entitlements/packs |
| `erp/DESIGN.md` | design system, brand, action lifecycle + error formula (§9-10) |
| `erp/TESTING.md` | test tiers, test-DB safety rules + local cluster setup, never-delete guard list |
| `.claude/commands/work.md` | `/work` flow, Linear labels, phase-to-spec map, reviewer dispatch, coverage |
| `erp/docs/CODEMAPS/<module>.md` | routes, services, tables, file paths per module (read FIRST before exploring) |

---

## Model & Subagent Policy (cost control)

Delegate non-trivial work to subagents so heavy reading stays out of main context, and pick the cheapest tier that does the job well. Match by TIER, not model name; swap only the right column when the lineup changes.

| Tier | Use for | Current model |
|------|------|------|
| **Cheap/fast** | search, file lookup, listing, mechanical edits, simple Q&A | `haiku` |
| **Standard** | coding, reviews, docs, multi-file changes, most `/work` steps | `sonnet` |
| **Top** | hard architecture, tricky debugging, financial/accounting correctness | `opus` (justify first) |

Never default to the top tier; start smaller and escalate only if the smaller model struggles.

---

## How We Build (every coding task, main loop AND subagents)

### Lazy-first ladder: understand, then climb to the first rung that holds

Read the code the change touches and trace the real flow FIRST (start at the codemap). Never shorten the reading, only the solution. Then:

1. **Does this need to exist at all?** Speculative = skip it, say so in one line. (YAGNI)
2. **Already in the monorepo? Reuse it.** Order: `erp/docs/CODEMAPS/<module>.md` → `packages/shared` + `packages/ui` → canonical primitives (`formatMoneyAmount` / `formatQuantity` / `MoneyInput` / `QuantityInput` / shared entity pickers / percent inputs / `lookupEnum`: **NEVER hand-roll these**) → shared domain services (`ApAgingService`, `resolvePackUnit`, `runDurableGated`). Find existing code / blast radius with the code graph: `graphify query "<what>" --graph study/ops/graphify/graph.json` (or `explain`/`affected`/`path`; see `study/ops/graphify/README.md`). Deps must point DOWN toward accounting/inventory, enforced by `study/ops/graphify/check-drift.sh` (`/harden` gates on it).
3. **Framework/stdlib does it?** Use it (Next 16, Nest built-ins, Drizzle, date-fns).
4. **Native platform feature?** DB CHECK constraint over app validation, CSS over JS, Postgres over hand-rolled logic, shadcn/ui over a custom component.
5. **Already-installed dependency?** Use it. Never add a dep for what a few lines do; check `package.json` first.
6. **One line?** One line.
7. **Only then:** the minimum code that works.

Bug fix = root cause, not symptom: grep every caller, fix the shared function once. Finish the whole job: every call site, plus a guard test when the pattern could come back; never leave the rest as an "optional follow-up". Deletion over addition; boring over clever; small focused files (200-400 lines, 800 max). Mark deliberate shortcuts `// ponytail: <ceiling>, <upgrade trigger>`. Skills for a focused pass: `ponytail` / `ponytail-review` / `ponytail-audit` / `ponytail-debt`.

### Running tests (CRITICAL: applies to every agent, every session)

Test tiers, the integration/test-DB safety rules and the test-writing policy live in `erp/TESTING.md`.

Parallel and batched suite runs deadlock the machine and read other agents' half-written files. So:

- **Run only the tests that are necessary**: the exact spec files covering what changed. Never a whole package, never "the full suite".
- **One suite at a time, sequentially.** Never batch several files into one run, never run suites in parallel (no `&`, no multiple background runs, no turbo/pnpm fan-out across packages).
- **Large or full suites are deferred** to the very end, after ALL tasks are finished, and run **only when the founder explicitly says so** (or the founder runs them). Never on your own initiative.
- **SWC transpiles, `tsc` type-checks; never swap them.** SWC (`nest build`, `@swc/jest`, dev) strips types without checking, so green jest/build proves NOTHING about types. The only type check is the package's own `typecheck` script (incremental `tsc` with a cache in `node_modules/.cache/tsc`): API `cd erp/apps/api && NODE_OPTIONS=--max-old-space-size=12288 pnpm typecheck > tsc.out; echo $?`, web `cd erp/apps/web && pnpm typecheck`. Never bare `npx tsc --noEmit` (no cache: cold multi-minute run, writes nothing for the next run).
- Typecheck/lint/i18n:check: once, at the end, on a settled tree, per affected app. Never after each small edit; during rapid UI/fix iteration make the edit, say it is unverified, and offer a check in one line. Whole-app `next build` / `pnpm build` count as large runs.
- Use the full spec filename (`items.service.spec`, not `items.service`): a loose pattern silently matches several suites, which is batching. Never start a run while one is going: manual runs go through the machine lock, `erp/scripts/test-lock.sh run -- <cmd>` (`pgrep -f` matches other sessions' wait-loop shells and waits forever). The pre-push hook takes the same lock. Don't re-run a suite that already passed unless its files changed since.
- Is a failure pre-existing? `git diff --quiet HEAD -- <file>` or `git show HEAD:<path>`, never stash/pop.
- Commands: API `cd erp/apps/api && npx jest <filename-pattern> --no-coverage` (confirm "Test Suites: 1"; `--testPathPatterns` silently matches 0 files in Jest 30, and `pnpm ... test` exits 0 on no match). Web/shared `cd <package> && npx vitest run <fragment>` (`pnpm --filter @zerupt/web test -- <path>` does NOT filter; it runs everything). Never pipe a check to `tail` without reading its real exit code.
- Vitest: `vi.mock("@zerupt/shared", ...)` blanks formatters AND the label layer; spread `...(await importOriginal())` first. Snapshots are evidence: never bulk `-u`; classify every changed line first.

### Delegation mandate (subagents do NOT reliably inherit this file)

Enforcement lives in the delegation prompt. Every delegation prompt must state:

- **Implementation tasks:** paste the lazy-first ladder + reuse targets above.
- **Reviewer/auditor agents** (`code-reviewer`, `foundations-reviewer` (whole-page/commit compliance with this file), `accounting-reviewer`, `security-reviewer`, `nestjs-reviewer`, `database-reviewer`, ...): NO lazy/minimal framing. They stay maximally paranoid about money, auth and tenant paths.
- **Subagents WRITE tests, they do NOT run them.** Say verbatim: "Do NOT run jest or vitest in any form, and no typecheck, lint, i18n:check or build." The main loop runs the necessary suites per the rules above. Only exception: a task that genuinely needs iteration (e.g. realigning positional DB mocks) may name ONE spec file in the prompt, run sequentially, max 3 runs, never alongside another run. Tests are written where money, accounting or auth logic lives (resolvers, posting listeners, planners, endpoints); no snapshot or per-form wiring tests by default; never touch unrelated tests. Ask for an inventory of WROTE vs RAN. Never ask for "test counts" or "confirm it's green".
- **No destructive git** in subagents: no checkout, stash, reset, restore, clean, revert, commit, worktree (read-only git is fine). To undo its own edit an agent rewrites the file. No whole-file `json.dump` rewrites of `messages/*.json`. Say in the prompt that other sessions have uncommitted edits in the tree. If edits vanish, check `git stash list` / `git fsck --lost-found` before redoing.
- **Empty, truncated or odd agent report?** Read `git status` / `git diff --stat` for ground truth; don't re-ask the agent.
- Pass `model:` on every Agent call.
- **Subagents never spawn subagents.**
- **Parallel agents get disjoint file lists**; a helper two of them need is extracted once, never written twice.

### Never lazy about (non-negotiable)

- **Understanding the problem** before editing.
- **Money / accounting correctness**: double-entry balance, VAT/GST, COGS, multi-currency, period controls. FX fails loud, never silently defaults. 100% test coverage.
- **Multi-tenant isolation**: every query tenant-scoped; never leak across tenants to save a line.
- **Auth / security**: 100% coverage, validate client AND server, never hardcode secrets, immutable audit log for every mutation.
- **Defensive UX**: retail users aren't tech-savvy. Loading/error/empty/success states, confirm destructive actions, debounce buttons, handle races, warn before data loss (`erp/DESIGN.md` §9-10). Ask "what's the dumbest thing a user could do here?"
- **Immutability**: return new objects, never mutate (mechanics in `~/.claude/rules/common/coding-style.md`).
- **i18n from day one**: ar + en, `en/` is source of truth, never hardcode strings (`pnpm --filter @zerupt/web i18n:check` for parity). CSS logical properties only, never physical `margin-left`/`padding-right`.
- **No em dashes** in product copy or UI strings.

---

## Repos & house mechanics

| Repo | Path | Remote | Content |
|------|------|--------|---------|
| `zerupt-erp` | `/Zerupt/erp/` | `github.com/HussainBedawala/zerupt-erp.git` | all code: apps, packages, migrations |
| `zerupt-internal` | `/Zerupt/` (root) | `github.com/HussainBedawala/zerupt-internal.git` | non-code: CLAUDE.md, study/, agent-os/, .claude/ |

- NEVER mix them. **`cd erp` before branching/committing code.** Both push to `origin main`; root repo is private.
- pnpm only · TypeScript strict · API-first · conventional commits, all-lowercase subject (commitlint), body lines <100 chars.
- Quote bracket paths in zsh: `git add "apps/web/src/app/[locale]/layout.tsx"`.

## Tech stack (non-negotiable)

| Layer | Technology |
|-------|-----------|
| Frontend | Next.js 16 + React 19, shadcn/ui + Tailwind, TanStack Query, Zustand, next-intl v4 (ar/en) |
| Backend | NestJS modular monolith, Drizzle ORM, pg-boss on Neon (no Redis), NestJS EventEmitter |
| AI service | FastAPI (Python), LiteLLM, pgvector |
| Database | Neon Postgres: admin DB + one DB per tenant (in cells); Supabase Auth |
| Hosting | Vercel (web), Railway (API + AI), Neon, Supabase (Auth + Storage) |
| Testing | Jest (API), Vitest (web/shared), pytest (AI), gstack `/browse` + `/qa` for browser checks (no Playwright suite) |
| CI/CD | GitHub Actions, Turborepo, pnpm workspaces |

**Architecture:** modular monolith (NOT microservices), event-driven side effects. Supabase JWT carries `tenant_id`; tenant context resolves the per-tenant Drizzle connection (DI tokens `TENANT_DB` per request, `ADMIN_DB` singleton; drivers: admin `neon-http`, tenant `neon-serverless`). Zerupt is the only brand: `merpec` appears in code only as a legacy migration source (`tools/merpec-export`, migration replay); never re-add a second brand.

```
erp/apps/{web,api,ai,website}  erp/packages/{shared,db,db-admin,tenant-context,ui}  erp/docs/CODEMAPS/
```

---

## Cross-cutting gotchas

- **API contract version, not commit**: `API_CONTRACT_VERSION` (`packages/shared/src/release-header.ts`) rides the `x-zerupt-release` header; tabs reload only when API > web. Bump in the SAME PR as a breaking change (an old tab would crash/misread/miswrite: renamed/removed/retyped/re-meant field, newly required request field, stricter validation, removed endpoint, unhandled enum, changed error code). Additive = no bump; prefer expand-then-contract; when in doubt bump. Full rules in that file.
- **Render API enums via `lookupEnum(map, v, fallback)`** (`@zerupt/shared`), never `MAP[v]`; client-derived keys carry `// enum-local: <why>`. Enforced by lint rule `zerupt/enum-lookup`.
- **Printed documents bind to the DOCUMENT's language**, never the viewer's UI locale. No `useTranslations`/`useLocale` inside a printed document tree; thread labels from the document label layer. Only exemption: the POS shift reports, X and Z (till printouts; documented in their headers). Scope print audits by what RENDERS (`features/zatca/**`, `pos/**`, `invoices/**` render onto documents from outside `print/**`). See `erp/docs/CODEMAPS/print.md`.
- **Validate with the real parser, never string surgery**: parse URLs with `URL`, then check the parsed parts (`startsWith` left `/\evil.com` open).
- **Validate layout/format constants against the WORST-CASE country**, never the first customer's (a column that fit KWD-no-tax broke Indian GST invoices).
- **`check-drift.sh` through a pipe lies**: `| tail` reports 0 while the checker exits 1. Read the violation-count line; run it from the ROOT repo.
- **Never run local code against prod**: `railway run node dist/...` runs YOUR tree (incl. other sessions' uncommitted migrations) with prod credentials. Background work starts only in the server process (`@ServerProcessOnly`), and every CLI boots via `bootstrapCli`, which refuses when the build's migrations differ from the database's (2026-12-15: an ops CLI applied an uncommitted DROP COLUMN to all prod tenants).
- **Code review**: fix all findings (CRITICAL→LOW) in the same session via `erp/.review-findings.md` (gitignored); delete when done.

## Performance budget (Neon bills every awake minute; users are far from Singapore)

- **Push over poll.** No `refetchInterval`/timer network call under 5 min; stop at terminal state and in hidden/idle tabs. Use `useLiveChanges` (SSE). Enforced by lint rule `zerupt/bounded-poll` (`perf-poll:` comment = justification).
- **Never hold or wake the DB on a timer.** Schedules go in the 02:00 UTC `@NightlyJob` window; no idle-open connections; LISTEN only with a subscriber.
- **Display-only dashboards** read canonical report services; precompute what is read often (`gl_daily_balances` + readiness fallback); one overview endpoint, not N calls.
- **Every new query:** tenant-scoped, `EXPLAIN (ANALYZE, BUFFERS)` on the largest tenant, indexed (no index without a reader), server-paginated, batched in imports.
- **Cache safe reads** with explicit staleTime/revalidate and tenant in the key; `enabled` for anything not visible; nav links `prefetch={false}`.
- **Page weight:** per-route-group i18n (`i18n/message-scopes.ts`; core <200 KB, `/login` <260 KB), heavy libs dynamically imported, list payloads only shown fields. Reviewer: `perf-reviewer`. Evidence: `study/ops/perf/`.
- **Vercel bills every function call.** Static or ISR over per-request rendering; no new server route, middleware work or `force-dynamic` without a named reason; never fetch on the server what the client already has cached.
- **One request per screen job.** Before adding an API call, check whether an existing endpoint or query key already returns it; no duplicate fetches of the same data on one screen.
- **Plan for 1000 tenants on a bootstrapped budget.** Any change whose cost grows per tenant, per tab or per minute needs a `ponytail:` note with its ceiling, or `perf-reviewer` sign-off.

## CI/CD guardrails (set Nov 2026; never weaken without the founder)

- **One pipeline: `erp/.github/workflows/ci.yml`.** Never add a second deploy or check workflow; extend `ci.yml`. Required check is "CI pass". Details in `erp/CLAUDE.md`.
- **CI runs no tests** (typecheck, lint, SQL/snapshot/i18n guards, build only). The pre-push hook runs typecheck plus the related suites (forced money/tenant/auth set, overflow policy: `erp/TESTING.md`), sequentially under the machine lock; they must pass LOCALLY before every push to main.
- **Checks run once, in GitHub Actions, on changed packages only** (`scripts/ci/changes.sh` is the single source of app paths). Vercel and Railway never re-run lint, typecheck or tests (Dockerfile has no `tsc`; `ignoreBuildErrors` only under CI/Vercel).
- **No Vercel git, preview or dev builds** (`git.deploymentEnabled: false` in each `vercel.json`). Developers test locally; frontends deploy only via `vercel deploy --prebuilt` from `ci.yml` on `main`.
- **Railway deploys api/ai** with Wait for CI; its `watchPatterns` in `railway.json` must match what the code imports. New shared package used by the API = add it there.
- **Budget:** GitHub Actions capped at $10/month. Don't add jobs, matrices, scheduled workflows or larger runners without saying the minute cost.
- **Never delete `NEXT_PUBLIC_BUILD_SHA`, `/api/version` or the deploy freshness check**; they stop stale overwrites. The API's `TenantResolverGuard` stays the fail-closed authority.

## Brand & design

Spec: Paper "Zerupt Design System" + `erp/DESIGN.md` (palette, type, glass allow-list, banned colours/fonts, logo, action lifecycle §9-10). Components use roles only: no raw Tailwind palette classes, no raw hex, no `text-[Npx]`. Glass only on floating chrome.

## SOP & tools

- **`/work`**: Linear issue → research → plan → TDD → review → verify → commit (labels, phase specs, reviewer dispatch, coverage live in `.claude/commands/work.md`). **`/website`**: website issues. **`/harden <module>`**: ledger-first hardening program, resumable via `study/<module>/_hardening-log.md`.
- Specs: design `agent-os/product/modules/`, as-built `agent-os/engineering/`, feature list `agent-os/product/feature-catalog/`. Study notes: `study/<phase>/<topic-kebab>/README.md`.
- Use the gstack `/browse` skill for ALL web browsing, never `mcp__claude-in-chrome__*`.

## Keeping this file healthy

Update when a gotcha is found (add) or fixed upstream (remove), or a convention is set. Keep under 200 lines; tables over prose. Generic mechanics live in `~/.claude/rules/common/`; layer-specific rules live in the layer's CLAUDE.md (table above). Durable code lessons go in these files (shared with every developer), not in private agent memory.
