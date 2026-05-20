# PageV2 Production Readiness

`PageV2` is moving toward a limited production profile, but the current package still treats it as opt-in. This document tracks the supported production-shaped contract as it hardens.

## Current Production Guard

The production profile is enabled with `EnvConfig.production = T`. A production open currently requires:

- `StorageEngine { PageV2 }`
- `DurabilityPolicy { Sync }`
- a compatible `MANIFEST`
- exclusive ownership of the environment home through `owner.lock`

Unsupported production combinations fail before mutable storage opens. The legacy engine, `WriteNoSync`, and `NoSync` do not carry a production-readiness claim.

Production open marks `MANIFEST` as `state=dirty`. A successful close rewrites it as `state=clean`. Reopening a dirty but otherwise compatible manifest is allowed so recovery can inspect the WAL/page state before the next clean close.

## Current Failure Classes

- `DbProductionProfile`: the caller requested production mode with an unsupported engine or durability policy.
- `DbManifestMismatch`: the environment manifest is missing required production identity data or does not match the requested profile.
- `DbEnvOpen`: the environment is already owned in this process or the production owner lock already exists.
- `DbDurabilityAmbiguous`: a log record was appended but the following sync failed, so process-restart visibility and power-loss durability are intentionally reported as different claims.
- `DbRecoveryRequired`: a commit record is visible in WAL but the live page tree could not be updated safely, so mutating work must stop until close/reopen recovery replays the authoritative log.

## Still Required Before Real Production Use

- cleaner-driven space compaction, numeric space-amplification targets, and performance bounds
- first-class operational verify wired through the environment API
- broader read/cursor isolation coverage beyond the current snapshot-cursor, commit-failure cleanup, commit-sync ambiguity, post-commit apply failure, and no-wait writer-gate checks
- record/page cleaner and space reuse
- verify, backup, salvage, stats, and compatibility tooling
- deterministic fault matrix expansion, randomized crash testing, fuzzing, and soak gates

Until those gates are met, use the production flag as a contract guard and test target, not as a blanket production endorsement.
