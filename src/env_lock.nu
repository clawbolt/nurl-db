// nurl-db/src/env_lock.nu — production owner lock boundary.
//
// Runtime owner-lock helpers currently live in env.nu because NURL's compiler
// still has a low import-graph lexer limit. Keep this file as the documented
// module boundary so the helpers can move here when that limit is lifted.
