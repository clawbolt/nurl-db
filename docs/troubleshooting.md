# Troubleshooting

## `DbBackupRequiresClosed`

The backup source is still open or `owner.lock` exists. Close all database, transaction, and cursor handles, then call `env_close`. If the owning process crashed, verify that no process still owns the environment before removing a stale lock and running `verify_home`.

## `DbBackupTargetExists`

Backups refuse to overwrite an existing directory. Choose a new target path or remove the old backup directory after confirming it is no longer needed.

## `DbVerifyFailed`, `DbBadMagic`, `DbChecksum`, Or `DbBadFormat`

Treat these as hard verification failures inside the durable prefix unless the failure is known to be a physical tail truncation. Run `verify_home` first, then `salvage_home` if you need a read-only export of recoverable records.

The corruption test matrix classifies missing page files, bad manifests, and damaged backup sets separately so operators can distinguish restore/backup misuse from hard storage corruption.

## `DbRecoveryRequired`

A commit record may already be visible in WAL, but the live environment could not apply it safely. Stop mutating the handle, close if possible, and reopen the environment so WAL recovery becomes authoritative. If the close reaches the log-close boundary, `env_close` returns success and leaves the manifest dirty for the recovery open.

## `DbIo` From `env_close`

The close path did not finish releasing durable state, or production owner-lock cleanup failed. The environment handle remains owned by the caller, and duplicate opens stay rejected. Retry `env_close` after the transient failure clears. If only the production manifest clean-marker write failed, close succeeds with a dirty manifest and the next open performs the normal recovery check.

## `DbDurabilityAmbiguous`

The commit record was appended, but the sync failed. The current process applies the committed record because recovery can observe it, but the caller did not receive a power-loss durability promise. Reopen and verify before making external promises based on that write.

## Manifest Mismatch

Production manifests record the expected `PageV2` profile and file layout. A mismatch usually means the directory belongs to a different engine/profile or has been edited. Do not force-open it; inspect `MANIFEST`, run `verify_home` if the manifest is syntactically valid, and restore from a verified backup if needed.

## Salvage Expectations

Salvage is an export path, not repair. It may recover committed WAL records even when the page file is damaged or missing, but it does not promise to reconstruct every historical value after log cleaning or incompatible format changes.
