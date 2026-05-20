---
title: feat: Expand PageV2 Test Coverage 50x
type: feat
status: active
date: 2026-05-21
origin: docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md
deepened: 2026-05-21
---

# feat: Expand PageV2 Test Coverage 50x

## Overview

Expand `PageV2` test coverage from a broad hand-written suite into an auditable, scenario-counted release gate that reports at least 50x more logical test-case coverage for the limited-production profile.

"50x" should not mean creating thousands of nearly identical `*_test.nu` files. It should mean multiplying executed scenario cases across the dimensions that matter for a production embedded ordered KV database: operation histories, B+tree shapes, transaction states, crash points, corruption classes, manifest/profile combinations, cleaner boundaries, backup/restore paths, and scale profiles. The default fast suite should remain usable locally; the 50x target belongs to an explicit extended/release coverage profile.

All paths are relative to the `nurl-db/` package root unless explicitly prefixed with `nurl-repo/` or the workspace root.

## Problem Frame

The production requirements chose a single-owner embedded ordered KV database, `Sync` durability as the production default, a PageV2 page-cache-backed B+tree plus WAL, deterministic fault injection, randomized crash/reopen soak, and executable release gates (see origin: `docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md`). The production-readiness work has since added the PageV2 limited-production profile, manifest/owner lock, page-file recovery, production B+tree structure, transaction failure semantics, cleaner retention, fault/soak gates, operational tools, benchmarks, and review fixes.

The current test surface is strong in breadth: 84 `*_test.nu` programs, deterministic fault points, crash seeds, soak seeds, and benchmark scripts. The remaining risk is scale and auditability. A production user needs to know not just that tests exist, but which state space they cover, how many scenario cases were executed, which seeds and matrices can reproduce failures, and which gates must pass before `PageV2` is recommended.

The deepening pass keeps this as a test-coverage plan, not a production-feature plan. It tightens the central risk: a single headline case count can be gamed by easy repetitions. The release gate therefore needs both a total 50x floor and per-category minimums across logical behavior, durability faults, crash/replay, corruption, operations, and scale.

## Requirements Trace

- R1. Define a repository-owned meaning of "test case" and "50x coverage" that is auditable from test output and docs.
- R2. Preserve fast local feedback. `tests/run_tests.sh` must remain reasonable and deterministic; expanded coverage runs through explicit profiles.
- R3. Add a shared coverage profile/case ledger so matrix tests can count logical cases without duplicating boilerplate.
- R4. Expand logical correctness coverage across operation histories, key/value shapes, named databases, transactions, checkpoint, clean, reopen, cursor traversal, and recovery.
- R5. Expand deterministic PageV2 API/B+tree/cursor/transaction matrices so edge cases are represented as data-driven cases rather than scattered one-offs.
- R6. Expand fault-injection and crash/reopen coverage across every durable boundary that can classify state as committed, aborted, ambiguous, recovery-required, recoverable tail, or hard corruption.
- R7. Expand corruption coverage across WAL, page file, root maps, manifest, overflow, free-list, backup/restore, and mixed-file scenarios.
- R8. Expand operational coverage for verify, stats, backup, restore, salvage, cleaner, benchmark, and compatibility policy.
- R9. Add release-profile scripts and docs that report case counts, seed corpus, matrix dimensions, and expected runtime.
- R10. Keep all coverage clean-room and package-owned. External database projects may inform testing discipline, but no external test suites, APIs, or file formats are copied.
- R11. Prevent hollow coverage inflation by requiring category-level minimums, meaningful assertions, and reproducible failure evidence for every counted case.

## Scope Boundaries

- No production feature changes beyond test-only hooks, reporting helpers, or runner/profile plumbing needed to execute coverage.
- No claim that 50x scenario coverage alone makes `PageV2` generally production ready.
- No default-engine switch.
- No HA, replication, multi-process shared access, or online-backup expansion.
- No requirement to make weak durability modes production durable; weak modes may appear only in characterization cases with narrower assertions.
- No generated files committed solely to inflate counts. Matrix loops and profile-driven cases are preferred.
- No dependency on a third-party test framework. Use NURL test programs and shell runners already present in the repository.

## Context & Research

### Relevant Code and Patterns

- `tests/run_tests.sh`: Compiles and executes all deterministic `*_test.nu` programs through the import-root layout.
- `tests/run_crash_safety.sh`: Runs `tests/crash_worker.nu` across `NURL_DB_CRASH_SEEDS`, currently defaulting to `17 42 99 123 2026`.
- `tests/run_soak.sh`: Runs `tests/page_randomized_ops_test.nu` and `tests/crash_worker.nu` across seed/iteration profiles.
- `tests/run_benchmarks.sh`: Runs the benchmark worker with small and larger corpus settings.
- `tests/page_model_oracle_test.nu`: Small ordered-map oracle for public API behavior.
- `tests/page_randomized_ops_test.nu`: Seeded randomized public API workload over a small key universe and 40 steps.
- `tests/crash_worker.nu`: Durable/pending crash worker for current seed corpus.
- `tests/page_corruption_matrix_test.nu`: Current corruption classes: partial WAL tail, corrupted WAL record, corrupted root page, manifest mismatch.
- `tests/page_crash_matrix_test.nu`, `tests/fault_injection_test.nu`: Deterministic fault path coverage.
- `tests/page_btree_*_test.nu`, `tests/page_txn_*_test.nu`, `tests/page_*_test.nu`: Broad feature-specific PageV2 coverage to convert into larger matrices when the existing cases expose reusable dimensions.
- `docs/test-matrix.md`: Current release-gate test matrix.
- `docs/release-gates.md`: Current limited-production gate list.
- `docs/benchmarks.md`, `docs/operations.md`, `docs/troubleshooting.md`, `docs/production-v2.md`: Operational and release documentation that should report expanded coverage.
- `src/fault.nu`: Named fault vocabulary for deterministic storage-boundary failures.
- `src/errors.nu`: Error classifications that matrix tests should assert explicitly.
- `src/db.nu`, `src/env.nu`, `src/page_btree.nu`, `src/page_catalog.nu`, `src/page_recovery.nu`, `src/page_cleaner.nu`, `src/verify.nu`, `src/backup.nu`, `src/salvage.nu`, `src/stats.nu`: Main behavior surfaces covered by the expanded matrix.

### Institutional Learnings

- No `docs/solutions/` directory or `docs/solutions/patterns/critical-patterns.md` file exists in this repository. There are no local institutional learnings to carry forward.

### External References

- SQLite testing discipline: https://www.sqlite.org/testing.html
- SQLite corruption causes and durability pitfalls: https://www.sqlite.org/howtocorrupt.html
- Berkeley DB logging subsystem: https://docs.oracle.com/database/bdb181/html/programmer_reference/log.html
- Berkeley DB transaction subsystem: https://docs.oracle.com/database/bdb181/html/programmer_reference/txn.html

External references are used only for testing philosophy: systematic matrices, crash/fault evidence, and durability-boundary thinking. The implementation and test cases remain package-owned.

## Key Technical Decisions

- Define 50x by logical scenario cases, not by test file count. The current suite has 84 `*_test.nu` programs; as a conservative floor, the release profile should report at least `84 * 50 = 4,200` executed case events once the ledger lands.
- Introduce case accounting before adding more matrices. Without a ledger, "50x" is only an aspiration, not an engineering claim.
- Add coverage profiles: `fast`, `extended`, `release`, and `soak`. Fast remains developer-friendly; release is the auditable 50x gate.
- Prefer data-driven NURL loops over static file explosion. A single matrix test can execute hundreds of named cases and emit a reproducible case id for each.
- Keep PageV2 `Sync + production` as the primary release target. Legacy and weak durability modes appear only where differential or characterization coverage adds signal.
- Capture seeds and operation histories on failure. Expanded randomized coverage is only useful if failures can be replayed cheaply.
- Keep coverage dimensions orthogonal where possible. Operation history, fault point, data shape, and lifecycle transition should be visible as separate case axes.
- Treat benchmark/scale cases as correctness gates first and performance evidence second. A benchmark profile that silently skips verify/reopen is not a production coverage gate.
- Add category minimums in addition to the total count. A release profile that gets to 4,200 cases through only simple put/get histories must fail because it does not prove durability, corruption, cleaner, or operational behavior.
- Separate "scenario cases" from "assertions." A case may contain many checks, but it counts once only if it has a named setup, expected terminal class, and at least one state assertion that would fail on a meaningful regression.
- Make long-running evidence resumable. The release gate must replay a seed/history corpus independently of the full random soak so fixed bugs stay pinned.

## Coverage Budget

The first implementation unit should convert this planning budget into exact runner output. Until the measured baseline exists, use the conservative 4,200-case release floor derived from 84 existing `*_test.nu` files. The release profile should also enforce category floors so coverage stays balanced:

| Category | Minimum Share | What Counts |
| --- | ---: | --- |
| Logical model histories | 25% | operation histories checked against the ordered-map oracle |
| Deterministic API/B+tree/txn matrices | 20% | public API, tree-shape, cursor, transaction, and production-bound cases |
| Durability fault cases | 15% | injected storage-boundary failures with explicit terminal classes |
| Crash/replay corpus | 15% | seed/history cases that close abruptly or reopen through recovery |
| Corruption and recovery classification | 10% | damaged WAL/page/manifest/backup cases with expected classification |
| Operations and scale | 10% | verify, stats, backup, restore, salvage, cleaner, benchmark, and boundary cases |
| Reserved regression corpus | 5% | previously failing seeds or hand-curated bug histories |

The category shares are planning targets, not permanent product promises. If implementation discovers a category needs a different split, the plan may be updated as long as the release profile still protects all major production-risk surfaces.

## Open Questions

### Resolved During Planning

- Should this update the production-readiness plan? No. That plan records the production-hardening implementation. This is a new test-coverage plan.
- Does "50x" mean 50x more test files? No. It means at least 50x more logical executed scenario cases in the release profile, with a count report.
- Should fast local tests become 50x slower? No. Expanded coverage is opt-in through explicit profiles and release scripts.
- Should external database test suites be imported? No. Only testing principles are referenced; tests remain clean-room and package-owned.
- Can one category satisfy the 50x floor alone? No. The release gate needs category minimums as well as the total count.

### Deferred to Implementation

- Exact baseline case count after the first ledger pass. Use the 84-file floor until the ledger can count existing scenario cases more precisely.
- Exact release runtime budget. Establish after the first extended/release run; docs should record measured local runtime and hardware context.
- Exact seed corpus size. Start with deterministic fixed seeds and allow profile env vars to widen the corpus.
- Exact case id format. Choose during implementation, but it must include enough dimensions to reproduce failures.
- Exact category floor numbers after measuring baseline cost. Keep the percentages above as the planning default unless runtime or compiler limits force a documented adjustment.

## High-Level Technical Design

> *This illustrates the intended approach and is directional guidance for review, not implementation specification. The implementing agent should treat it as context, not code to reproduce.*

```mermaid
flowchart TD
    Profiles["Coverage profiles: fast / extended / release / soak"] --> Ledger["Case ledger and counters"]
    Profiles --> Matrix["Matrix test programs"]
    Matrix --> Model["Model oracle histories"]
    Matrix --> Faults["Fault and crash cases"]
    Matrix --> Corrupt["Corruption cases"]
    Matrix --> Ops["Verify / backup / salvage / stats cases"]
    Matrix --> Scale["Benchmark and scale cases"]

    Ledger --> Report["Coverage report output"]
    Model --> Gates["Release gates"]
    Faults --> Gates
    Corrupt --> Gates
    Ops --> Gates
    Scale --> Gates
    Report --> Gates
```

```mermaid
flowchart LR
    Case["case id"] --> Axes["profile + seed + operation + shape + lifecycle + fault"]
    Axes --> Run["execute scenario"]
    Run --> Assert["assert expected class"]
    Assert --> Count["increment pass/fail counters"]
    Count --> Repro["print reproducible seed/history on failure"]
```

## Implementation Units

- [x] **Unit 1: Coverage Profiles and Case Ledger**

**Goal:** Establish a shared definition of test cases, coverage profiles, and count reporting before multiplying the suite.

**Requirements:** R1, R2, R3, R9

**Dependencies:** None

**Files:**
- Create: `tests/page_test_profiles.nu`
- Create: `tests/page_case_ledger.nu`
- Create: `tests/run_coverage_matrix.sh`
- Test: `tests/page_case_ledger_test.nu`
- Modify: `tests/run_tests.sh`
- Modify: `tests/run_soak.sh`
- Modify: `tests/run_crash_safety.sh`
- Modify: `tests/run_benchmarks.sh`
- Modify: `docs/test-matrix.md`
- Modify: `docs/release-gates.md`
- Create: `docs/test-coverage-50x.md`

**Approach:**
- Add a tiny NURL-side helper for named profiles, repeat counts, seed lists, and case counters.
- Define a case event as one named scenario with explicit input dimensions and an asserted terminal class.
- Track case groups separately: logical model, deterministic matrix, durability fault, crash/replay, corruption, operations/scale, and regression corpus.
- Make runners print summary lines such as total cases, failed cases, profile, seed corpus, and release target.
- Keep `tests/run_tests.sh` deterministic and mostly unchanged except for accepting ledger-emitting tests.
- Add `tests/run_coverage_matrix.sh` as the explicit 50x release gate. It can orchestrate fast deterministic tests, extended matrix tests, crash seeds, soak seeds, benchmark/verify paths, and case-count checks.
- Document the 84-test-file conservative floor and the initial release target of at least 4,200 logical case events until a measured ledger baseline replaces it.
- Fail release mode when either the total floor or any category floor is missed. This prevents trivial repetition from satisfying the headline number.
- Treat a counted case as invalid if it does not declare its expected terminal class and emit a reproducible id.

**Execution note:** Test-first around the reporting contract. The first commit should make the ledger output verifiable before adding large matrices.

**Patterns to follow:**
- Import-root setup and compile style in `tests/run_tests.sh`.
- Seed/profile env var style in `tests/run_soak.sh` and `tests/run_crash_safety.sh`.

**Test scenarios:**
- Fast profile reports a small deterministic count and exits nonzero on any failed case.
- Release profile refuses to pass if the total case count is below the configured 50x floor.
- Release profile refuses to pass if one category is under its minimum even when the total is high enough.
- Custom seed env vars are reflected in the report.
- Case ids appear in failure output.
- A deliberately empty or assertion-free case is not counted.

**Verification:**
- Coverage output is deterministic and machine-readable enough to be copied into release notes.
- The repository has one obvious command for the 50x gate.
- The first coverage report can answer both "how many cases ran?" and "which risk categories did they cover?"

- [ ] **Unit 2: Model Oracle and Operation History Expansion**

**Goal:** Grow logical correctness coverage from small fixed histories to a broad matrix of operation histories with reproducible seeds.

**Requirements:** R4, R9

**Dependencies:** Unit 1

**Files:**
- Modify: `tests/page_model_oracle_test.nu`
- Modify: `tests/page_randomized_ops_test.nu`
- Create: `tests/page_history_matrix_test.nu`
- Create: `tests/page_model_profile_test.nu`
- Modify: `tests/engine_differential_test.nu`
- Modify: `docs/test-matrix.md`
- Modify: `docs/test-coverage-50x.md`

**Approach:**
- Expand the model from an 8-key, 40-step baseline into profile-driven key counts and step counts.
- Add named operation histories for ascending inserts, descending inserts, random inserts, duplicate updates, delete-heavy churn, checkpoint-heavy workloads, clean-heavy workloads, reopen-heavy workloads, and mixed transaction histories.
- Add multi-database histories so catalog/root-map behavior is validated under the same logical oracle.
- Add key/value shape axes: short inline values, overflow values, near-limit values, shared prefixes, sparse keys, and lexicographic boundary keys.
- Keep the in-test ordered map as the primary oracle. Use the legacy engine only where overlapping behavior is meaningful.
- Print the seed and operation history id on failure.
- Split random histories into stable profile tiers: small deterministic histories for fast feedback, medium corpora for pre-merge confidence, and larger corpora for release evidence.
- Track operation coverage so a seed corpus cannot accidentally contain only puts/gets while skipping deletes, transactions, checkpoint, clean, or reopen transitions.

**Patterns to follow:**
- Current `tests/page_model_oracle_test.nu` model helpers.
- Current `tests/page_randomized_ops_test.nu` seed-driven random walk.
- Current public API wrappers in `src/db.nu`.

**Test scenarios:**
- Every generated history preserves `database_count`, point lookup, and cursor count parity with the model.
- Checkpoint/reopen at several history positions preserves the model.
- Abort histories never leak uncommitted writes.
- Multi-database histories keep independent keyspaces and counts.
- Overflow and near-limit values round-trip through update, delete, checkpoint, and reopen.
- Randomized histories record operation counts and fail the profile if required operation classes are absent.

**Verification:**
- Extended profile executes hundreds to thousands of model cases with reproducible case ids.
- Any model mismatch reports operation history, seed, step, database, key, and expected/actual values.

- [ ] **Unit 3: Deterministic API, B+tree, Cursor, and Transaction Matrices**

**Goal:** Convert scattered PageV2 edge coverage into systematic deterministic matrices for the supported public API and storage structures.

**Requirements:** R4, R5

**Dependencies:** Unit 1

**Files:**
- Create: `tests/page_api_matrix_test.nu`
- Create: `tests/page_btree_shape_matrix_test.nu`
- Create: `tests/page_cursor_matrix_test.nu`
- Create: `tests/page_txn_matrix_test.nu`
- Modify: `tests/page_btree_lookup_path_test.nu`
- Modify: `tests/page_btree_space_policy_test.nu`
- Modify: `tests/page_txn_isolation_test.nu`
- Modify: `tests/page_reader_stability_test.nu`
- Modify: `docs/test-matrix.md`
- Modify: `docs/test-coverage-50x.md`

**Approach:**
- Add deterministic matrices for database open/create/reopen, put/get/delete/count, cursor first/next/prev/seek, transaction commit/abort, and reader/writer conflict cases.
- Cover B+tree shapes by forcing leaf-only, root split, multi-level internal, overflow chain, free-list reuse, sibling merge, sibling redistribution, and root compression cases.
- Cover cursor stability over empty DB, single record, internal boundary, after update, after delete, after checkpoint, after clean, and after reopen.
- Cover transaction semantics over same key, different keys, different named databases, read-your-writes, latest-visible reads, active cursor conflict, append failure, sync ambiguity, and post-commit apply failure.
- Reuse existing unit tests as focused regression tests; matrices add systematic breadth rather than replacing them.

**Execution note:** Characterization-first for cases already covered by existing tests, then expand the matrix axes.

**Patterns to follow:**
- Existing `tests/page_btree_*_test.nu` focused structure checks.
- Existing `tests/page_txn_*_test.nu` failure classification tests.

**Test scenarios:**
- Every B+tree shape passes structural verify and ordered cursor traversal.
- Cursor seek/prev/next remains correct at page boundaries and after structural changes.
- Transaction failure classes match documented errors.
- Production bounds are enforced across direct API and transaction paths.

**Verification:**
- Matrix tests report case counts by API, tree-shape, cursor, and transaction groups.
- Existing focused regressions still pass and remain easy to debug.

- [ ] **Unit 4: Fault Injection and Durability Classification Matrix**

**Goal:** Multiply deterministic fault coverage across all critical storage boundaries and assert the exact expected error/recovery class.

**Requirements:** R6, R9

**Dependencies:** Units 1-3

**Files:**
- Modify: `src/fault.nu`
- Modify: `tests/fault_injection_test.nu`
- Modify: `tests/page_crash_matrix_test.nu`
- Create: `tests/page_fault_matrix_test.nu`
- Create: `tests/page_durability_class_matrix_test.nu`
- Modify: `tests/page_txn_sync_failure_test.nu`
- Modify: `tests/page_txn_apply_failure_test.nu`
- Modify: `tests/page_db_create_sync_failure_test.nu`
- Modify: `docs/test-matrix.md`
- Modify: `docs/test-coverage-50x.md`

**Approach:**
- Build a matrix across current fault points: WAL append/sync, page write/sync, checkpoint append/sync, recovery read, tail truncate, close, page flush, commit apply, cleaner delete, manifest write, lock cleanup, and backup.
- For each applicable fault, assert one terminal class: no durable change, committed-visible, `DbDurabilityAmbiguous`, `DbRecoveryRequired`, `DbLockConflict`, recoverable tail, hard corruption, or clean rollback.
- Include phase variants: before db-create, during db-create, before commit record, after commit append, after sync, during page apply, during checkpoint, during clean, during backup, and during close.
- Ensure faults do not only test error returns; they must reopen and verify the durable state when the fault could have crossed a durability boundary.
- Keep weak durability mode cases characterization-only, with narrower promises documented in the expected class.

**Patterns to follow:**
- `src/fault.nu` named fault point discipline.
- `tests/page_txn_sync_failure_test.nu` and `tests/page_txn_apply_failure_test.nu` classification style.

**Test scenarios:**
- A failure before durable commit never appears after reopen.
- A failure after durable append but before sync returns ambiguous when appropriate.
- A post-commit apply failure forces recovery-required and blocks further mutation.
- Faults during checkpoint/clean/backup never delete the only recovery boundary.
- Faults during close preserve retryable lifecycle contracts.

**Verification:**
- Release coverage reports fault cases by fault point, lifecycle phase, and expected class.
- Any unexpected error class fails the matrix even if no data was lost.

- [ ] **Unit 5: Crash, Soak, and Replay Corpus Expansion**

**Goal:** Turn crash/reopen and soak coverage into a large reproducible corpus rather than a small seed smoke test.

**Requirements:** R4, R6, R9

**Dependencies:** Units 1-4

**Files:**
- Modify: `tests/crash_worker.nu`
- Create: `tests/page_crash_history_worker.nu`
- Modify: `tests/run_crash_safety.sh`
- Modify: `tests/run_soak.sh`
- Modify: `tests/page_randomized_ops_test.nu`
- Create: `tests/page_replay_corpus_test.nu`
- Create: `tests/corpus/pagev2-seeds.txt`
- Create: `tests/corpus/pagev2-histories.txt`
- Modify: `docs/test-matrix.md`
- Modify: `docs/release-gates.md`
- Modify: `docs/test-coverage-50x.md`

**Approach:**
- Expand `crash_worker.nu` from one durable key and one pending key into profile-driven histories with multiple named databases, committed transactions, aborted transactions, checkpoints, cleaner calls, and reopen points.
- Add a replayable corpus file for important seeds and hand-curated histories. Start with a reviewable curated corpus, then grow it only with meaningful regression seeds or explicitly chosen release histories.
- Let `run_crash_safety.sh` distinguish `fast`, `extended`, and `release` seed corpora.
- Let `run_soak.sh` run multiple operation profiles and record derived seed formulas so failures can be replayed exactly.
- Add a replay-corpus test that runs previously failing or hand-selected histories without relying on long soak duration.
- Add abrupt-close modes that intentionally skip the normal clean `env_close` path after selected durable boundaries, so recovery is exercised more like a crash than a polite reopen.
- If shell-level process termination is practical in the runner, add a release-only worker mode that exits at named lifecycle points; if not, document the remaining gap and keep the abrupt-close simulation explicit.
- Preserve the old simple worker as a smoke case, but do not let it dominate release case counts.

**Patterns to follow:**
- Current seed env var handling in `tests/run_crash_safety.sh` and `tests/run_soak.sh`.
- Current import-root compile-once worker pattern.

**Test scenarios:**
- Durable committed records survive every crash history.
- Aborted/in-flight records never appear after reopen.
- Crash around checkpoint and clean preserves either old or new safe state, never a mixed state.
- Multi-database crash histories preserve catalog/root-map ownership.
- Replaying a listed corpus seed reproduces the same case id and result.
- Abrupt-close cases leave the manifest dirty when expected and clear it only after successful recovery.

**Verification:**
- Release profile executes enough crash/soak cases to contribute materially to the 4,200-case floor.
- Failure output contains seed, history id, step, and profile.
- The release evidence distinguishes simulated abrupt close from any true process-kill coverage that the runner can support.

- [ ] **Unit 6: Corruption, Recovery, Backup, and Salvage Matrix**

**Goal:** Expand hard-corruption and operational recovery coverage so `verify`, `backup`, `restore`, and `salvage` are tested under realistic damaged states.

**Requirements:** R7, R8, R9

**Dependencies:** Units 1 and 4

**Files:**
- Modify: `tests/page_corruption_matrix_test.nu`
- Modify: `tests/verify_test.nu`
- Modify: `tests/backup_restore_test.nu`
- Modify: `tests/salvage_test.nu`
- Modify: `tests/stats_test.nu`
- Create: `tests/page_ops_matrix_test.nu`
- Create: `tests/page_backup_corruption_test.nu`
- Create: `tests/page_salvage_matrix_test.nu`
- Modify: `docs/operations.md`
- Modify: `docs/troubleshooting.md`
- Modify: `docs/test-matrix.md`
- Modify: `docs/test-coverage-50x.md`

**Approach:**
- Expand corruption axes across WAL header/body/trailer, partial tail, page magic, page checksum, page id mismatch, root-map version mismatch, page-file identity mismatch, manifest contradictions, overflow chain corruption, free-list corruption, missing log file, and mixed backup files.
- Classify each corruption as recoverable tail, hard open failure, verify failure, backup failure, salvage-readable, or unsupported format.
- Run `verify_home`, `env_verify`, `backup_home`, `restore_home`, `salvage_home`, and stats over clean and damaged states where appropriate.
- Ensure backup/restore coverage includes closed clean environment, dirty environment rejection, copied manifest/page/log mismatch, and restore-then-verify.
- Keep salvage read-only and never repair in place.

**Patterns to follow:**
- Current `tests/page_corruption_matrix_test.nu` mutation helpers.
- Operational wrapper style in `src/verify.nu`, `src/backup.nu`, `src/salvage.nu`, and `src/stats.nu`.

**Test scenarios:**
- Verify catches structural corruption before open would silently trust it.
- Backup rejects dirty or inconsistent sources.
- Restore rejects incomplete backup sets.
- Salvage emits readable records from the latest valid recovery path and refuses to mutate source files.
- Stats remain readable for clean environments and fail predictably on hard corruption.

**Verification:**
- Corruption coverage reports case counts by damaged component and expected classification.
- Operational tools have matrix evidence, not only happy-path examples.

- [ ] **Unit 7: Scale, Benchmark, and Boundary Coverage**

**Goal:** Add scale-oriented correctness and benchmark coverage that exercises production limits without hiding behind tiny examples.

**Requirements:** R5, R8, R9

**Dependencies:** Units 1-3

**Files:**
- Modify: `tests/page_benchmark_worker.nu`
- Modify: `tests/run_benchmarks.sh`
- Create: `tests/page_scale_matrix_test.nu`
- Create: `tests/page_boundary_values_test.nu`
- Modify: `tests/page_production_bounds_test.nu`
- Modify: `docs/benchmarks.md`
- Modify: `docs/release-gates.md`
- Modify: `docs/test-coverage-50x.md`

**Approach:**
- Add scale profiles for record counts, key distributions, value sizes, update/delete churn, checkpoint frequency, cleaner frequency, backup size, verify size, and reopen time.
- Keep benchmark output structured enough to track record count, operation class, elapsed time if available, storage bytes, WAL files, page file bytes, free pages, and verify result.
- Add boundary-value tests for minimum/maximum supported key and value lengths, overflow threshold crossings, record-count limits, and production-profile rejection paths.
- Separate benchmark pass/fail correctness from performance targets. The initial gate should verify completion and sanity; later docs can add numeric thresholds from observed baselines.

**Patterns to follow:**
- Current `tests/page_benchmark_worker.nu` workload labels.
- Runtime-enforced bounds in `src/config.nu` and `tests/page_production_bounds_test.nu`.

**Test scenarios:**
- Scale profile can insert, read, scan, update, delete, checkpoint, clean, verify, backup, restore, and reopen a larger corpus.
- Boundary key/value sizes pass or fail according to production profile docs.
- Cleaner and free-list stats behave under update/delete churn.
- Benchmarks fail loudly if data verification fails, even if timing output exists.

**Verification:**
- `tests/run_benchmarks.sh` contributes release-profile cases and emits benchmark dimensions.
- Docs state observed baseline corpus sizes and no longer rely on toy examples for release evidence.

- [ ] **Unit 8: Release Gate Integration and Documentation**

**Goal:** Make the expanded coverage part of the PageV2 release decision rather than a separate optional experiment.

**Requirements:** R1, R2, R8, R9, R10

**Dependencies:** Units 1-7

**Files:**
- Modify: `docs/release-gates.md`
- Modify: `docs/test-matrix.md`
- Modify: `docs/test-coverage-50x.md`
- Modify: `docs/production-v2.md`
- Modify: `README.md`
- Modify: `nurl.toml`
- Create: `docs/release-evidence-template.md`
- Modify: `tests/run_coverage_matrix.sh`
- Modify: `tests/run_soak.sh`
- Modify: `tests/run_benchmarks.sh`

**Approach:**
- Add the 50x coverage gate to the limited-production profile requirements.
- Define which profile is required for local development, pre-merge, release candidate, and limited-production recommendation.
- Add a release evidence template with command outputs, case counts, seed corpus, benchmark corpus, known exclusions, and review status.
- Document that a passing 50x gate does not automatically switch the default engine.
- Include a short "coverage holes" section for unsupported future areas: MVCC/full serializable isolation, online backup, multi-process shared access, HA/replication, and broader production profiles.
- Keep docs honest when a matrix is wide but not deep enough in one dimension.
- Require the release evidence template to include category counts, total cases, failing-seed corpus status, measured runtime, and any categories intentionally below target with justification.
- Make "coverage holes" operational: each hole should name whether it blocks limited production, default-engine promotion, or a future broader production profile.

**Patterns to follow:**
- Current gate table style in `docs/release-gates.md`.
- Current guarantee/non-goal wording in `docs/production-v2.md`.

**Test scenarios:**
- Release script fails below the case-count floor.
- Release script fails below a category floor.
- Release script prints enough evidence to fill `docs/release-evidence-template.md`.
- Docs identify fast, extended, release, and soak commands unambiguously.

**Verification:**
- A reviewer can answer "what did 50x cover?" from docs and test output.
- The release gate is executable and does not imply unsupported production claims.

## System-Wide Impact

- **Interaction graph:** Test runners, PageV2 public API, fault injection, recovery, cleaner, verify, backup, salvage, stats, benchmarks, and release docs all become part of one coverage story.
- **Error propagation:** Matrix tests should assert exact `NurlDbErr` classifications so broad coverage does not mask downgraded errors.
- **State lifecycle risks:** Expanded tests will deliberately exercise partial commits, sync ambiguity, recovery-required state, dirty shutdown, cleaner interruption, bad manifest, and mixed backup sets.
- **API surface parity:** Public wrapper paths, transaction paths, cursor paths, and operational tool paths should all appear in the matrix; direct internal helpers should not be the only tested route.
- **Integration coverage:** Unit tests alone do not prove release readiness. The final evidence must include matrix counts, crash/soak seeds, corruption classification, verify/backup/restore, and benchmark/scale runs.

## Alternative Approaches Considered

- Static 50x file expansion: rejected because it would create noisy, hard-to-maintain test files without proving more state-space coverage.
- Pure randomized fuzzing: rejected because production debugging needs deterministic case ids and targeted matrix dimensions.
- External database test-suite import: rejected to preserve clean-room boundaries and because APIs/formats differ.
- One giant release test: rejected because failure localization would be poor. Shared helpers plus focused matrix programs keep debugging tractable.

## Success Metrics

- Release coverage profile reports at least 4,200 logical case events, or a stricter measured 50x baseline once Unit 1 computes the real starting point.
- Fast profile remains suitable for normal development and does not require long soak defaults.
- Every matrix failure prints a reproducible case id, seed/history when applicable, profile, and expected terminal class.
- `docs/test-coverage-50x.md` explains the coverage dimensions and current exclusions.
- `docs/release-gates.md` requires the 50x gate before any new limited-production recommendation.
- No change claims general production readiness or default-engine promotion.

## Risks & Dependencies

- NURL compiler/runtime limits may surface as matrix programs grow. Keep helpers small and split large matrices by domain if compile size becomes a blocker.
- Expanded release coverage may become too slow for everyday work. Preserve fast/extended/release profile separation.
- Case-count inflation can create false confidence. Each case must assert a meaningful outcome and be grouped by dimension in the report.
- Randomized coverage can become flaky if seeds depend on environment state. Use deterministic seed formulas and clean per-case directories.
- Fault tests can overfit current implementation details. Keep expected classes tied to public durability/recovery contracts.
- More coverage may expose real PageV2 bugs. Those should become focused fix plans or work units, not be papered over by weakening assertions.

## Documentation / Operational Notes

- Update `docs/test-matrix.md` from a list of current tests into a coverage map with dimensions, profile names, and case-count expectations.
- Add `docs/test-coverage-50x.md` as the canonical explanation of the 50x claim.
- Update `docs/release-gates.md` so release evidence requires the coverage report.
- Keep README language conservative: `PageV2` can have a stronger test gate without becoming default production automatically.
- Record any long-running release profile command with expected runtime, seed counts, and benchmark corpus sizes once measured.

## Sources & References

- **Origin document:** [docs/brainstorms/2026-05-20-production-v2-page-engine-requirements.md](../brainstorms/2026-05-20-production-v2-page-engine-requirements.md)
- **Related plan:** [docs/plans/2026-05-20-002-feat-pagev2-production-readiness-beta-plan.md](2026-05-20-002-feat-pagev2-production-readiness-beta-plan.md)
- **Current test matrix:** [docs/test-matrix.md](../test-matrix.md)
- **Current release gates:** [docs/release-gates.md](../release-gates.md)
- **SQLite testing discipline:** https://www.sqlite.org/testing.html
- **SQLite corruption notes:** https://www.sqlite.org/howtocorrupt.html
- **Berkeley DB logging subsystem:** https://docs.oracle.com/database/bdb181/html/programmer_reference/log.html
- **Berkeley DB transaction subsystem:** https://docs.oracle.com/database/bdb181/html/programmer_reference/txn.html
