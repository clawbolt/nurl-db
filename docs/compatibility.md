# Compatibility Policy

`nurl-db` formats are package-owned and clean-room. They are not Berkeley DB or Berkeley DB Java Edition compatible.

## Current Format Surface

| Surface | Current Version | Compatibility Rule |
| --- | ---: | --- |
| Package | `0.1.0` | Development package version; not a storage format version. |
| WAL record format | `1` | Required for `.ndb` records. Unsupported versions fail before decode. |
| Page file format | `1` | Required for `pages-v2.ndp` pages. Unsupported versions fail before page use. |
| Page checkpoint payload | `4` | Current production-readiness root-map payload with global allocation frontier and checkpoint-safe free-list. |
| Manifest | `NURLDB-MANIFEST-1` | Required for production profile identity. |

Version `1`, `2`, and `3` page checkpoint payloads are compatibility bridges for earlier experimental data. Version `4` is the only current production-readiness checkpoint writer.

## Manifest Identity

Production manifests must match the requested profile:

- `engine=page-v2`
- `durability=sync`
- `page-size=4096`
- `page-file=pages-v2.ndp`
- `log-magic=NDB1`
- `state=clean` or `state=dirty`

A mismatch returns `DbManifestMismatch`. Do not edit manifests to force-open an environment.

## Upgrade Rules

- Back up and verify before opening an environment with a newer package version.
- New writers must continue to fail loudly on unsupported WAL/page/checkpoint versions.
- A migration path must be implemented as explicit code and tests before a release says it can read and rewrite older data.
- Silent fallback from page-file root recovery to checkpoint snapshots is not allowed for production compatibility.

## Downgrade Rules

Downgrades are unsupported unless a specific release document says otherwise. Older packages may not understand newer checkpoint payloads, page files, or manifest fields. Restore from a backup created by the older version instead of opening a newer environment with an older binary.

## Test Coverage

- `tests/compatibility_policy_test.nu` checks package/WAL/page/checkpoint constants and manifest mismatch behavior.
- `tests/page_format_compat_test.nu` checks historical checkpoint payload recognition.
- `tests/manifest_test.nu` checks production manifest identity and clean/dirty state transitions.
