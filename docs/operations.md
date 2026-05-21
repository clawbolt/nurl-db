# Operations

This document describes the supported operational procedures for the current `PageV2` production-readiness branch. `PageV2` is still explicit opt-in; use `StorageEngine { PageV2 }`, `DurabilityPolicy { Sync }`, and `production T` for the staged production profile.

## Verify

Use `verify_home home` on a closed environment or `env_verify env` on a live handle. Verification checks the manifest when present, scans WAL records, rebuilds the `PageV2` catalog from the latest durable checkpoint plus WAL, validates page/catalog structure, and runs the conservative B+tree space-policy verifier.

The closed-home operational tools share the same durable inspection path internally, so verify, stats, backup validation, salvage, and cleaner preflight agree on manifest, page-file, root-map, and WAL interpretation.

Successful verification returns `VerifyReport` with WAL counts, checkpoint LSN, database/key/page counts, overflow/free/retired page counts, and page-file bytes.

## Stats

Use `stats_home home` for closed-directory metrics or `env_stats env` for live metrics. `env_stats` includes live handle counters, lock count, and whether the environment has entered recovery-required mode. Both APIs report WAL bytes, checkpoint age, retained log/page state, cleaner eligibility, and page/catalog counters.

## Backup

`backup_home source target` is close-required. It rejects a source that is open in the current process or has an owner lock, rejects an existing target directory, copies `MANIFEST`, `pages-v2.ndp`, and `.ndb` log files, syncs the target directory best-effort, and runs `verify_home target` before returning success.

`restore_home backup target` uses the same copy-and-verify path. A copied directory that fails verify is a failed backup/restore, not a degraded success.

The release matrix exercises rejected open-environment backups, target-exists restore failures, corrupted backup manifests, and restore-then-verify behavior.

Online backup is intentionally out of scope for this milestone.

## Salvage

`salvage_home home` is read-only and best-effort. It first tries normal page-file recovery. If durable page recovery fails, it falls back to replaying valid WAL records into an in-memory catalog and returns exported `PageCatalogKv` entries. Salvage never rewrites the source environment.

Use salvage to export recoverable keys for inspection. Do not treat salvage output as an in-place repair.

The salvage matrix verifies that damaged page files are detected by verify/stats while salvage can still export log-replayable records without recreating or mutating the missing page file.

## Checkpoint And Clean

`env_checkpoint env` flushes dirty page state and publishes a root-map checkpoint only after catalog preflight succeeds. `env_clean env` writes and verifies a fresh checkpoint before retiring older WAL files. Cleaner retirement is file-granular and conservative.

## Owner Lock

Production mode creates `owner.lock` while the environment is open. A clean `env_close` removes it. If close fails, retry close with the same handle; do not remove the lock manually unless you have already verified the owning process is gone and have run `verify_home`.
