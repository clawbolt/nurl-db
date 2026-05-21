# PageV2 Production Readiness

`PageV2` is opt-in and now has a narrow limited-production candidate profile. This document tracks what that profile permits and what still blocks broader production use.

## Current Production Guard

The production profile is enabled with `EnvConfig.production = T`. A production open currently requires:

- `StorageEngine { PageV2 }`
- `DurabilityPolicy { Sync }`
- a compatible `MANIFEST`
- exclusive ownership of the environment home through `owner.lock`

Unsupported production combinations fail before mutable storage opens. The legacy engine, `WriteNoSync`, and `NoSync` do not carry a production-readiness claim.

The current named profile is `page-v2-limited-production-2026-05`. Its workload bounds are:

- single-owner embedded process
- ordered KV workloads up to 10,000 records
- keys up to 256 bytes
- values up to 4,096 bytes
- explicit operational use of checkpoint, clean, verify, backup, restore, and salvage procedures

Production write paths enforce these bounds with `DbProductionProfile`. Updates to existing records remain allowed at the record limit, and an explicit transaction can replace a deleted record without exceeding the limit.

Production open marks `MANIFEST` as `state=dirty`. A successful close normally rewrites it as `state=clean`. If the clean-marker write itself fails, close still succeeds with a dirty manifest because dirty reopen is the documented recovery path. Reopening a dirty but otherwise compatible manifest is allowed so recovery can inspect the WAL/page state before the next clean close.

## Current Failure Classes

- `DbProductionProfile`: the caller requested production mode with an unsupported engine or durability policy, or a production write would exceed the named profile's record/key/value bounds.
- `DbManifestMismatch`: the environment manifest is missing required production identity data or does not match the requested profile.
- `DbEnvOpen`: the environment is already owned in this process or the production owner lock already exists.
- `DbDurabilityAmbiguous`: a log record was appended but the following sync failed, so process-restart visibility and power-loss durability are intentionally reported as different claims.
- `DbRecoveryRequired`: a commit record is visible in WAL but the live page tree could not be updated safely, so mutating work must stop until close/reopen recovery replays the authoritative log. This is a mutating-operation signal; if `env_close` closes the log after this state, it releases ownership and returns success.
- `DbIo` from `env_close`: close did not complete before ownership could be released, or production owner-lock cleanup failed. The environment handle remains owned by the caller and can be closed again after the transient failure clears. A production clean-marker write failure is handled as a dirty-close fallback and does not return `DbIo`.

## Completed Gates

- production profile guard with manifest and owner lock
- page-file/root-map recovery with checkpoint-published allocation/free-list state
- multi-level B+tree, overflow pages, copy-on-write updates/inserts/deletes, conservative merge/redistribution, and structural/space-policy verification
- no-wait transaction and reader/writer conflict semantics with explicit commit failure classes
- conservative WAL cleaner preflight and checkpoint-safe page reuse
- deterministic fault matrix, randomized model tests, crash-safety harness, and soak runner
- first-class verify, backup/restore, salvage, and stats APIs
- benchmark runner, compatibility policy, release-gate docs, and default-engine policy tests
- systemic internal refactor that named lifecycle/profile, engine dispatch, transaction runtime, PageV2 storage, durable inspection, and shared test-runner boundaries without changing the public API or file formats

## Still Required Before Broader Production Use

- stronger serializable or MVCC isolation beyond the current no-wait lock model, latest-visible transaction reads, and stable snapshot cursors
- record-level compaction and numeric space-amplification targets
- larger benchmark corpus with hardware details and repeated runs
- online backup, HA/replication, and multi-process shared access, if those become product goals
- explicit upgrade/migration tooling before claiming compatibility across future format changes
- external data-integrity review before any real deployment recommendation

The production flag is now meaningful only for the limited profile. It is not a blanket production endorsement.
