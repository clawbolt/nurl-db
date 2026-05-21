# PageV2 Release Evidence Template

Use this template for any `page-v2-limited-production-2026-05` recommendation. A completed evidence file is a release artifact, not a guarantee that `PageV2` should become the default engine.

## Candidate

- Package version:
- Git commit:
- Profile: `page-v2-limited-production-2026-05`
- Engine: `PageV2`
- Durability: `Sync`
- Production flag: `EnvConfig.production = T`
- Workload bounds: 10,000 records, 256-byte keys, 4,096-byte values

## Required Commands

```sh
tests/run_tests.sh
(cd /tmp && /absolute/path/to/nurl-db/tests/run_tests.sh)
NURL_DB_COVERAGE_PROFILE=release tests/run_coverage_matrix.sh
tests/run_crash_safety.sh
tests/run_soak.sh
tests/run_benchmarks.sh
```

Run these commands serially for local evidence. The runners share package-local build/import-root directories and are not intended to mutate those directories concurrently.

## 50x Coverage Output

Paste the final `coverage-floor` and `coverage-evidence` lines:

```text
coverage-floor profile=release name=total actual=4200 floor=4200 status=ok
coverage-floor profile=release name=logical actual=1050 floor=1050 status=ok
coverage-floor profile=release name=deterministic actual=840 floor=840 status=ok
coverage-floor profile=release name=fault actual=630 floor=630 status=ok
coverage-floor profile=release name=crash actual=630 floor=630 status=ok
coverage-floor profile=release name=corruption actual=420 floor=420 status=ok
coverage-floor profile=release name=ops actual=420 floor=420 status=ok
coverage-floor profile=release name=regression actual=210 floor=210 status=ok
coverage-evidence profile=release ...
```

## Seed And Corpus Evidence

- Crash seeds file: `tests/corpus/pagev2-seeds.txt`
- Crash histories file: `tests/corpus/pagev2-histories.txt`
- Soak iterations:
- Failing seed/history tuples: none / listed below

## Benchmark Evidence

- Command:
- `NURL_DB_BENCH_COUNT`:
- `NURL_DB_BENCH_LARGE_COUNT`:
- `NURL_DB_BENCH_VALUE_CASES`:
- Hardware/OS:
- Output retained at:

## Operational Evidence

- Verify:
- Stats:
- Backup:
- Restore:
- Salvage:
- Cleaner:

## Review Status

- Data-integrity review:
- Security review:
- Performance review:
- P1/P2 findings closed:

## Known Exclusions

- MVCC and full serializable isolation:
- Online backup:
- Multi-process shared access:
- HA/replication:
- Broader production profile:
- Default-engine promotion:

## Decision

- Recommendation:
- Owner:
- Date:
- Rollback/mitigation:
