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
NURL_DB_BENCH_VALUE_CASES="32 64 512" tests/run_benchmarks.sh
```

The script compiles `tests/page_benchmark_worker.nu` once, runs the worker from the same import-root layout as the rest of the suite, and prints one line per workload. By default it runs both the small smoke corpus and a larger `NURL_DB_BENCH_LARGE_COUNT=1000` corpus so point-get regressions cannot hide behind only tiny data:

```text
benchmark profile=page-v2-limited-production-2026-05 workload=put count=96 value_bytes=64 elapsed_ms=15 status=ok extra=96
```

`extra` is workload-specific: visible record count, found count, checkpoint LSN, removed log files, verified page count, or copied bytes. The scale matrix test is the correctness companion to the benchmark worker; benchmark timing output is not accepted as evidence unless verify/backup/restore and reopen checks also pass.

## Current Local Baseline

Captured on 2026-05-21 from the local development machine with `NURL_DB_BENCH_COUNT=96`, `NURL_DB_BENCH_LARGE_COUNT=1000`, and `NURL_DB_BENCH_VALUE_BYTES=64`.

| Workload | Count | Value Bytes | Elapsed ms | Extra |
| --- | ---: | ---: | ---: | ---: |
| put | 96 | 64 | 28 | 96 |
| point-get | 96 | 64 | 2 | 96 |
| update | 96 | 64 | 17 | 96 |
| transaction-batch | 96 | 64 | 111 | 192 |
| ordered-scan | 192 | 64 | 0 | 192 |
| delete | 96 | 64 | 21 | 96 |
| checkpoint | 96 | 64 | 22 | 964 |
| clean | 96 | 64 | 16 | 126 |
| recovery-open | 96 | 64 | 2 | 96 |
| verify | 96 | 64 | 5 | 4 |
| backup | 96 | 64 | 25 | 3738954 |
| restore | 96 | 64 | 26 | 3738954 |
| put | 1000 | 64 | 234 | 1000 |
| point-get | 1000 | 64 | 23 | 1000 |
| update | 1000 | 64 | 344 | 1000 |
| transaction-batch | 1000 | 64 | 20005 | 2000 |
| ordered-scan | 2000 | 64 | 1 | 2000 |
| delete | 1000 | 64 | 495 | 1000 |
| checkpoint | 1000 | 64 | 663 | 10004 |
| clean | 1000 | 64 | 746 | 1322 |
| recovery-open | 1000 | 64 | 194 | 1000 |
| verify | 1000 | 64 | 483 | 35 |
| backup | 1000 | 64 | 742 | 40966090 |
| restore | 1000 | 64 | 728 | 40966090 |

These numbers are intentionally modest. They are useful for regression detection and support-bound honesty; they are not GB-scale performance claims.

Point lookups now descend the `PageV2` B+tree to the target leaf instead of materializing a full-tree snapshot. `database_count` recursively reads leaf counts without decoding values, but it is still O(page count), not metadata-backed. Cursor scans intentionally remain snapshot-based for stable cursor semantics.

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
- Multiple value-size cases through `NURL_DB_BENCH_VALUE_CASES`
- Long-run storage amplification measurements after repeated update/delete/checkpoint/clean cycles
- Recovery and verify timings after cleaner activity and after backup/restore
- Review of any benchmark-driven code changes for recovery and durability regressions
