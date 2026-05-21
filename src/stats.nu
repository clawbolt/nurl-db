// nurl-db/src/stats.nu — read-only operational statistics.

$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/engine.nu`
$ `nurl-db/src/page_engine.nu`
$ `nurl-db/src/page_file.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_recovery.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/recovery.nu`
$ `nurl-db/src/cleaner.nu`
$ `nurl-db/src/lock.nu`
$ `nurl-db/src/env.nu`

pub : DbStats {
    i wal_file_count
    i wal_bytes
    i record_count
    i latest_checkpoint_lsn
    i highest_commit_lsn
    i checkpoint_age
    i latest_log_file
    i partial_tail
    i page_file_bytes
    i database_count
    i key_count
    i page_count
    i dirty_pages
    i overflow_pages
    i free_pages
    i retired_pages
    i cleaner_eligible_bytes
    i lock_count
    i open_databases
    i open_transactions
    i open_cursors
    i recovery_required
}

@ __stats_sum_i ( Vec i ) xs → i {
    : ~ i total 0
    : ~ i k 0
    ~ < k ( vec_len [i] xs ) {
        : ?i got ( vec_get [i] xs k )
        ?? got { T n → = total + total n F _ → {} }
        = k + k 1
    }
    ^ total
}

@ __stats_page_file_bytes s home → !i NurlDbErr {
    : String path ( page_file_path home )
    ? ! ( file_exists ( string_data path ) ) {
        ( string_free path )
        ^ @ !i NurlDbErr { T 0 }
    } {}
    : !i IoErr size_r ( file_size ( string_data path ) )
    ( string_free path )
    ?? size_r {
        T n → ^ @ !i NurlDbErr { T n }
        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbIo } }
    }
}

@ __stats_cleaner_eligible_bytes s home → !i NurlDbErr {
    : !( Vec CleanerFileUtilization ) NurlDbErr util_r ( cleaner_file_utilization_home home )
    ?? util_r {
        F e → ^ @ !i NurlDbErr { F e }
        T util → {
            : ~ i total 0
            : ~ i k 0
            ~ < k ( vec_len [CleanerFileUtilization] util ) {
                : ?CleanerFileUtilization got ( vec_get [CleanerFileUtilization] util k )
                ?? got { T u → = total + total . u obsolete_bytes F _ → {} }
                = k + k 1
            }
            ( vec_free [CleanerFileUtilization] util )
            ^ @ !i NurlDbErr { T total }
        }
    }
}

@ __stats_from_scan_catalog s home LogScanResult scan RecoveryInfo info PageCatalog catalog i lock_n i open_db i open_tx i open_cur i recovery_required → !DbStats NurlDbErr {
    : !i NurlDbErr page_bytes_r ( __stats_page_file_bytes home )
    ?? page_bytes_r {
        F e → ^ @ !DbStats NurlDbErr { F e }
        T page_bytes → {
            : !i NurlDbErr cleaner_r ( __stats_cleaner_eligible_bytes home )
            ?? cleaner_r {
                F e → ^ @ !DbStats NurlDbErr { F e }
                T cleaner_bytes → ^ @ !DbStats NurlDbErr { T @ DbStats {
                    . scan file_count
                    ( __stats_sum_i . scan file_sizes )
                    . info record_count
                    . info latest_checkpoint_lsn
                    . info highest_commit_lsn
                    - . scan max_lsn . info latest_checkpoint_lsn
                    . scan highest_file_id
                    . scan partial_tail
                    page_bytes
                    ( page_catalog_db_count catalog )
                    ( page_catalog_record_count catalog )
                    ( page_catalog_page_count catalog )
                    ( page_catalog_dirty_page_count catalog )
                    ( page_catalog_overflow_page_count catalog )
                    ( page_catalog_free_page_count catalog )
                    ( page_catalog_retired_page_count catalog )
                    cleaner_bytes
                    lock_n
                    open_db
                    open_tx
                    open_cur
                    recovery_required
                } }
            }
        }
    }
}

pub @ stats_home s home → !DbStats NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !DbStats NurlDbErr { F e }
        T scan → {
            : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_scan scan )
            ?? info_r {
                F e → {
                    ( log_scan_result_free scan )
                    ^ @ !DbStats NurlDbErr { F e }
                }
                T info → {
                    : !PageCatalog NurlDbErr cat_r ( page_recover_scan_with_home scan ( page_engine_default_page_size ) home T )
                    ?? cat_r {
                        F e → {
                            ( log_scan_result_free scan )
                            ^ @ !DbStats NurlDbErr { F e }
                        }
                        T catalog → {
                            : !DbStats NurlDbErr stats_r ( __stats_from_scan_catalog home scan info catalog 0 0 0 0 0 )
                            ( page_catalog_free catalog )
                            ( log_scan_result_free scan )
                            ^ stats_r
                        }
                    }
                }
            }
        }
    }
}

pub @ env_stats Environment env → !DbStats NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : s home ( string_data . . st config home )
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !DbStats NurlDbErr { F e }
        T scan → {
            : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_scan scan )
            ?? info_r {
                F e → {
                    ( log_scan_result_free scan )
                    ^ @ !DbStats NurlDbErr { F e }
                }
                T info → {
                    : !DbStats NurlDbErr stats_r ( __stats_from_scan_catalog home scan info . st page_catalog ( lock_count . st locks ) . st open_databases . st open_transactions . st open_cursors ? . st recovery_required 1 0 )
                    ( log_scan_result_free scan )
                    ^ stats_r
                }
            }
        }
    }
}
