// nurl-db/src/page_inspect.nu — read-only PageV2 durable inspection helpers.

$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/recovery.nu`
$ `nurl-db/src/cleaner.nu`
$ `nurl-db/src/page_file.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_catalog_verify.nu`
$ `nurl-db/src/page_replay.nu`

pub @ page_inspect_page_file_bytes s home → !i NurlDbErr {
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

pub @ page_inspect_checkpoint_file LogScanResult scan i checkpoint_lsn → !i NurlDbErr {
    : i n ( vec_len [NdbRecord] . scan records )
    : ~ i k 0
    ~ < k n {
        : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
        ?? got {
            T rec → {
                ? == . rec lsn checkpoint_lsn {
                    ? != . rec kind ( ndb_record_page_checkpoint ) {
                        ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    } {}
                    : ?i file_opt ( vec_get [i] . scan record_files k )
                    ?? file_opt {
                        T file_id → ^ @ !i NurlDbErr { T file_id }
                        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
}

pub @ page_inspect_cleaner_eligible_bytes s home → !i NurlDbErr {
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

pub @ page_inspect_recover_scan_with_home LogScanResult scan i page_size s home b has_home → !PageCatalog NurlDbErr {
    ^ ( page_replay_recover_scan_with_home scan page_size home has_home )
}

pub @ page_inspect_recover_home s home i page_size → !PageCatalog NurlDbErr {
    ^ ( page_replay_recover_home home page_size )
}

pub @ page_inspect_verified_catalog_from_scan s home LogScanResult scan i page_size → !PageCatalog NurlDbErr {
    : !PageCatalog NurlDbErr cat_r ( page_inspect_recover_scan_with_home scan page_size home T )
    ?? cat_r {
        F e → ^ @ !PageCatalog NurlDbErr { F e }
        T catalog → {
            : !v NurlDbErr verify_r ( page_catalog_verify_all catalog )
            ?? verify_r {
                F e → {
                    ( page_catalog_free catalog )
                    ^ @ !PageCatalog NurlDbErr { F e }
                }
                T _ → ^ @ !PageCatalog NurlDbErr { T catalog }
            }
        }
    }
}

pub @ page_inspect_recovery_info LogScanResult scan → !RecoveryInfo NurlDbErr {
    ^ ( recovery_inspect_scan scan )
}
