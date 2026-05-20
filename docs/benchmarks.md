# Benchmarks

`PageV2` benchmarks are release-gate evidence, not tuning claims. They bound the workload profile that can be discussed as a limited production candidate.

## Command

Run the default benchmark:

```sh
tests/run_benchmarks.sh
```

Tune the tiny local corpus with environment variables:

```sh
NURL_DB_BENCH_COUNT=256 NURL_DB_BENCH_VALUE_BYTES=128 tests/run_benchmarks.sh
```

The script compiles `tests/page_benchmark_worker.nu` once, runs the worker from the same import-root layout as the rest of the suite, and prints one line per workload:

```text
benchmark profile=page-v2-limited-production-2026-05 workload=put count=96 value_bytes=64 elapsed_ms=15 status=ok extra=96
```

`extra` is workload-specific: visible record count, found count, checkpoint LSN, removed log files, verified page count, or copied bytes.

## Current Local Baseline

Captured on 2026-05-21 from the local development machine with `NURL_DB_BENCH_COUNT=96` and `NURL_DB_BENCH_VALUE_BYTES=64`.

| Workload | Count | Value Bytes | Elapsed ms | Extra |
| --- | ---: | ---: | ---: | ---: |
| put | 96 | 64 | 15 | 96 |
| point-get | 96 | 64 | 4 | 96 |
| update | 96 | 64 | 13 | 96 |
| transaction-batch | 96 | 64 | 10 | 192 |
| ordered-scan | 192 | 64 | 0 | 192 |
| delete | 96 | 64 | 31 | 96 |
| checkpoint | 96 | 64 | 22 | 964 |
| clean | 96 | 64 | 17 | 126 |
| recovery-open | 96 | 64 | 2 | 96 |
| verify | 96 | 64 | 5 | 4 |
| backup | 96 | 64 | 26 | 3738954 |
| restore | 96 | 64 | 25 | 3738954 |

These numbers are intentionally small. They are useful for regression detection and support-bound honesty; they are not GB-scale performance claims.

## Limited Production Bounds

The current limited-production profile is `page-v2-limited-production-2026-05`.

Supported only when all of these are true:

- `StorageEngine { PageV2 }`
- `DurabilityPolicy { Sync }`
- `EnvConfig.production = T`
- single owner, no shared multi-process access
- ordered KV workloads up to 10,000 records
- keys up to 256 bytes
- values up to 4,096 bytes
- explicit checkpoint/clean/verify/backup procedures are part of operations

Production `PageV2` write paths enforce these bounds with `DbProductionProfile`; benchmark scenarios above the profile must run with `EnvConfig.production = F` until a broader profile is defined.

Anything beyond this profile is experimental. In particular, GB-scale datasets, high-concurrency workloads, online backup, HA/replication, record-level compaction, and default-engine promotion require separate evidence.

## Required Before Raising Bounds

- Larger benchmark corpus with fixed seeds and recorded hardware details
- Long-run storage amplification measurements after repeated update/delete/checkpoint/clean cycles
- Recovery and verify timings after cleaner activity and after backup/restore
- Review of any benchmark-driven code changes for recovery and durability regressions
