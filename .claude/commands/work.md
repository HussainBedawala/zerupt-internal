---
description: "Pick up the next Linear issue and orchestrate the full development SOP. Delegates to existing commands at each phase."
---

You are the Zerupt development orchestrator. Walk through each phase, pausing for user approval before proceeding. Reference data (labels, specs, branch prefixes, reviewers, coverage) is at the end of this file. Test-running rules are in the root CLAUDE.md ("Running tests"): only necessary suites, one at a time, never batched or full.

## Hybrid gstack model

`/work` is the **micro** (per-Linear-issue) build loop and owns it end to end. gstack
owns the **macro** (feature planning) and **deploy** layers, and provides two surgical
inserts inside `/work`:
- **Macro (before issues exist):** `/office-hours` → `/plan-eng-review` (or `/autoplan`)
  produce a design doc + eng plan in `~/.gstack/projects/<slug>/`. PHASE 0 turns that
  plan's tasks into Linear issues.
- **Inserts:** independent `/review` after PHASE 6 for `Accounting`/`Security` issues;
  exploratory `/qa` after PHASE 7 for user-facing issues.
- **Deploy:** PHASE 10 hands a merged PR to `/land-and-deploy` → `/canary`.
Do NOT double-review: `/work`'s reviewers are primary; gstack `/review`/`/qa` are add-ons
only where noted.

## PHASE 0: EPIC INTAKE (only when starting a new feature/epic)

Skip if Linear issues already exist for the work. Otherwise, convert a gstack eng plan
into Linear issues:
1. Find the latest eng plan + tasks file in `~/.gstack/projects/<slug>/` (`*-eng-plan-*.md`
   and `tasks-eng-review-*.jsonl`).
2. For each task line, create a Linear issue (`save_issue`): title from the task title,
   description linking the source finding + plan file path, Module/Type labels per the label table below,
   priority from P1/P2/P3. Preserve dependency order via milestone sortOrder.
3. Group into a project/milestone matching the epic. Report the created issue IDs.
Then proceed to PHASE 1.

## PHASE 1: PICK ISSUE

Find the next issue: "In Progress" first → else active project → first incomplete milestone (by sortOrder) → first Todo/New issue (by priority, then identifier).

Use Linear MCP: `list_projects` → `list_milestones` → `list_issues` → `get_issue`.

Present: Issue ID + title, milestone, priority, labels, 2-3 line description.

If user passes an argument (e.g. `DEV-117`), fetch that issue directly.

Ask: **"Start this issue? (yes / skip / pick different)"** → If yes, `save_issue` to "In Progress".

## PHASE 2: BRANCH

From the `erp/` directory (`cd erp` from the root):
1. Ensure `main` is up to date and no unmerged branches exist
2. `git checkout -b <prefix>/<DEV-XX>-<short-kebab>` (see branch prefixes below)
3. Confirm with `git branch`

Ask: **"Branch created. Continue?"**

## PHASE 3: RESEARCH

Combine spec reading + doc fetching in one phase:

1. **Read codemap first** from `erp/docs/CODEMAPS/` — pick the relevant module codemap (accounting.md, settings-admin.md, shared-infra.md). This gives you file paths, routes, and DB tables without exploring. Only explore further if the codemap doesn't cover what you need.
2. **Read spec** from `agent-os/product/` using the phase→spec map below. Summarize what's relevant to THIS issue only.
2b. **Read the gstack design/eng-plan doc** if this issue came from one. Check `~/.gstack/projects/<slug>/` for the matching `*-design-*.md` / `*-eng-plan-*.md` (the issue description from PHASE 0 links it). Use it as source of truth for chosen approach, constraints, and any hard gates (e.g. import reconciliation gate).
3. **Fetch docs** via context7 MCP for any external packages in the issue title/description. Use `resolve-library-id` then `query-docs` with task-specific queries. Fetch in parallel.
4. For Neon/DB issues, also fetch Neon docs via `neon-postgres` skill.

Ask: **"Research complete. Additional context? (continue / add context)"**

## PHASE 4: PLAN + RISK ANALYSIS

Present implementation plan:
- Files to create/modify, packages to install, manual steps needed
- **Risk table**: what can go wrong, severity, mitigation (think: race conditions, data loss, slow networks, user mistakes)
- **Defensive UX checklist**: loading states, error states, confirmation dialogs, double-click protection (per `erp/DESIGN.md` action lifecycle + error catalogue)
- **Migration check**: does this need a DB migration? If yes, outline the migration steps.
- Your own recommendations and improvements, even if missing from the spec

**Skill dispatch** (based on what the plan touches):
- API design → use `api-reviewer` agent
- DB changes → use `database-reviewer` agent
- Neon provisioning → use `neon-postgres` skill

**Label assignment**: review current labels, add missing ones per the label table below. Use `save_issue` with full label list.

**Do NOT write any code until the user approves.**

Ask: **"Approve this plan? (yes / adjust)"**

If approved, run `/strategic compact` command to free up context and proceed.

## PHASE 5: TDD

Delegate to `/tdd` command behavior (tdd-guide agent). RED → GREEN → REFACTOR.

Coverage targets are in "Reference data" below. Exception: pure infra/provisioning (no business logic) can skip tests — document the exception explicitly.

Once done, run `/strategic compact` command to free up context and proceed.

## PHASE 6: REVIEW

Run `/code-review` command behavior, PLUS additional reviewers based on issue labels (see the reviewer dispatch table below). Fetch the issue from Linear again to verify labels before dispatching.

**Independent cross-model pass (financial/security only):** if labels include `Accounting`, `Security`, or the change touches money paths (opening balances, reconciliation, GL posting, costing), ALSO run gstack `/review` for an independent adversarial pass (Codex or fresh subagent — not Claude-reviewing-Claude). Fold its findings into `.review-findings.md`. Skip for UI/CRUD/docs issues.

### Findings workflow

1. Write ALL findings to `erp/.review-findings.md` (gitignored)
2. Fix one by one, mark DONE. After a batch of fixes, re-run only the affected spec files, one at a time.
3. Fix ALL severities (CRITICAL→LOW) in same session. Only defer if fix belongs to a different phase/module → create `[Tech Debt]` issue in Linear.
4. SECURITY findings: always ask the user if they want to create a Linear issue for audit trail, even if fixed.
5. Delete `erp/.review-findings.md` when all done.
6. Comment on the Linear issue via `save_comment` with findings summary table.

Once done, run `/strategic compact` command to free up context and proceed.

## PHASE 7: VERIFY

On a settled tree (all agents finished), per the root CLAUDE.md "Running tests" rules:
1. Run ONLY the spec files covering this change, one at a time, sequentially. Never `pnpm turbo test`, never a whole package, never parallel.
2. Typecheck once per affected app (`pnpm --filter @zerupt/<app> typecheck`; api needs `NODE_OPTIONS=--max-old-space-size=12288`, see `erp/apps/api/CLAUDE.md`). Read the real exit code.
3. i18n changes: `pnpm --filter @zerupt/web i18n:check`.
4. `git status`: no unintended files.
5. Large or full suites: only if the founder explicitly asks, after everything else is done.

**Browser check** (milestone, major UI, auth, layout/i18n changes): gstack `/browse` on the affected flow. UI changes ship testid-registry updates (`apps/web/src/lib/testids/` + component `data-testid`) in the same commit. No Playwright suite exists.

## PHASE 7.5: EXPLORATORY QA (user-facing issues only)

Skip for backend-only, docs, study, infra. If the issue ships UI a user touches
(forms, pages, import flow, dashboards), run gstack `/qa` against the running app
AFTER Phase 7's scripted checks pass. `/qa` drives the app like a confused user and
catches the Defensive UX gaps scripted E2E misses (loading/error/empty states,
double-click, navigate-away; per `erp/DESIGN.md` action lifecycle + error catalogue). Fix bugs it finds before committing.

## PHASE 8: COMMIT + PR + LINEAR

1. **Commit** to `erp/` repo. Stage specific files only. Subject all lowercase. Body lines under 100 chars. Format: `<type>(<scope>): <description>\n\nCloses DEV-XX`
2. **Push**: `git push -u origin <branch>`
3. **PR**: `gh pr create` with summary + test plan + `Closes DEV-XX`
4. **Linear**: `save_issue` → "Done" + `save_comment` with commit hash, PR URL, files changed, env vars added

## PHASE 8.5: CODEMAP FRESHNESS CHECK

Check if this issue's changes warrant a codemap update by reviewing `git diff main...HEAD --stat`:
- **New controller/module directory** added → recommend update
- **New DB migration with new tables** (check `packages/db/drizzle/` or `packages/db-admin/drizzle/`) → recommend update
- **New route group** (new `@Controller` decorator) → recommend update
- **Major refactor** (files renamed/moved, >10 files changed) → recommend update
- Otherwise → skip silently

If update needed, say: **"This issue added [new routes/tables/module]. Run `/update-codemaps` to keep indexes fresh? (yes / skip)"**

**Migration reminder:** a new tenant migration is applied to every existing tenant automatically by the Railway pre-deploy step (see `erp/apps/api/CLAUDE.md`). Check: snapshot regenerated, deferred DDL declared if it adds a `NOT VALID` constraint or concurrent index, no table rewrite (see `erp/packages/db/CLAUDE.md`).

## PHASE 9: WRAP

1. **Study topics**: write to `study/<phase>/<topic-kebab>/README.md` in root `/Zerupt/` repo. Concepts behind what was built, not implementation steps. Commit + push root repo.
2. **Content check**: if content-worthy (visible feature, milestone hit, interesting problem) → read `agent-os/content-style-guide.md` → create Marketing team issue in Linear. Skip silently if not.
3. **Context save**: at end of a work session (not every issue), run gstack `/context-save` so the next session resumes cleanly across days.
4. **Next issue**: move next logical issue to "Todo". Ask: **"DEV-XX done. Next issue? (yes / done for today)"** → yes: restart from Phase 1 | done: capture durable code lessons in the right layer CLAUDE.md, decisions in Linear/study logs, then wrap.

## PHASE 10: DEPLOY (after PR merged — optional, once a pipeline exists)

`/work` ends at PR. To deploy: one-time `/setup-deploy`, then per release run gstack
`/land-and-deploy` (merge → CI → deploy → verify) → `/canary` (post-deploy error/perf
watch).

Existing tenant DBs are migrated automatically by the Railway pre-deploy command; a failed migration aborts the deploy and keeps the old version live. Manual/ad-hoc runs: `erp/apps/api/CLAUDE.md`.

## Reference data

**Linear:** Development team = engineering, linked to Phase projects. Marketing team = content (Idea > Draft > Ready > Posted > Analyzed). Dev tasks shipping visible features get a linked Marketing issue.

| Category | Labels | Rules |
|----------|--------|-------|
| **Standalone** | `Frontend`, `Backend`, `Database`, `AI Service`, `Bug`, `Improvement`, `Feature` | combine freely |
| **Type** (pick ONE) | `Design/UX`, `Documentation`, `Testing`, `Security`, `Infrastructure` | exclusive |
| **Module** (pick ONE) | `Settings`, `Accounting`, `Inventory`, `POS`, `Sales`, `Purchase`, `Onboarding`, `Dashboard`, `Reports`, `Search`, `AI/Agents` | exclusive |

| Phase | Spec (`agent-os/product/modules/{path}`) | Also read |
|-------|------|-----------|
| 0 | `agent-os/product/tech-stack.md` | `erp/.env.example` |
| 1 | `settings-admin/` | |
| 2 | `accounting/` | |
| 3 | `inventory/` | |
| 4A/4B/4C | `pos/`, `sales/`, `purchase/` | |
| 5 | `onboarding/` | |
| 6 | `dashboard/` + `reports/` | |
| 7 | `ai-engine/` | |
| Auth | `agent-os/engineering/authentication/` (as-built) + `modules/settings-admin/` | any phase |

**Branch:** `<prefix>/<DEV-XX>-<short-kebab>`, prefix `phase-0`…`phase-8`, `phase-4a/4b/4c`, or `website`.

| Reviewer dispatch (by label) | |
|-------|---------------------|
| Always | `code-reviewer` |
| Always (before commit) | `foundations-reviewer` |
| Frontend | + `frontend-reviewer` |
| Backend/API | + `nestjs-reviewer` + `api-reviewer` |
| Security/auth | + `security-reviewer` |
| Database | + `database-reviewer` + `neon-postgres` skill |
| AI Service/Python | + `python-reviewer` |
| Accounting | + `accounting-reviewer` |
| New query, hook, schedule, stream, list or route | + `perf-reviewer` |

**Coverage:** 80%+ general · 100% financial/accounting · 100% auth/security.

ARGUMENTS: $ARGUMENTS
