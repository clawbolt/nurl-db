# Release Gates

Release gates define what must be true before `PageV2` can be recommended for a production-shaped profile.

## Profile 1: Limited Production Opt-In

Name: `page-v2-limited-production-2026-05`

Allowed use:

- single-owner embedded process
- `PageV2`
- `Sync`
- `EnvConfig.production = T`
- ordered KV workloads within the runtime-enforced benchmark bounds
- explicit operational procedures for checkpoint, clean, verify, backup, restore, and salvage

Required gates:

| Gate | Command Or Evidence | Status |
| --- | --- | --- |
| Fast deterministic suite | `tests/run_tests.sh` | Required for every candidate |
| Import-root independence | run `tests/run_tests.sh` from `/tmp` | Required for every candidate |
| Crash-safety seed/history corpus | `tests/run_crash_safety.sh` with `tests/corpus/pagev2-seeds.txt` and `tests/corpus/pagev2-histories.txt` for release profile | Required for every candidate |
| Randomized soak and replay histories | `tests/run_soak.sh` | Required for every candidate |
| Benchmark and scale baseline | `tests/run_benchmarks.sh`, `tests/page_scale_matrix_test.nu`, `tests/page_boundary_values_test.nu` | Required for every candidate |
| 50x coverage profile | `NURL_DB_COVERAGE_PROFILE=release tests/run_coverage_matrix.sh` | Required after the 50x coverage plan lands |
| Verify/backup/restore | `tests/verify_test.nu`, `tests/backup_restore_test.nu`, examples | Required for every candidate |
| Compatibility policy | `tests/compatibility_policy_test.nu`, `docs/compatibility.md` | Required for every candidate |
| Default engine unchanged | `tests/default_engine_policy_test.nu` | Required until a separate default-switch plan lands |
| Data-integrity review | external or skill-based review focused on recovery/cleaner/ops | Required before real deployment |
| P1/P2 review findings | all data-safety, recovery, ownership, and cleaner findings closed | Required before real deployment |

If any gate fails, the release candidate is not eligible for limited production opt-in.

## Profile 2: Default Engine Candidate

Name: `page-v2-default-candidate`

This is not active. Default promotion requires a separate small plan and review.

Additional gates beyond Profile 1:

- larger benchmark corpus with hardware details and repeated runs
- storage amplification target and observed results after long update/delete cycles
- tested upgrade/migration path for all supported previous format versions
- longer soak window and persisted failing-seed corpus
- operator documentation reviewed independently
- explicit decision to replace legacy default behavior

## Current Decision

`PageV2` may be treated as a limited-production candidate only inside Profile 1 after all required commands pass for the release candidate. It must not become the default engine in this unit.
