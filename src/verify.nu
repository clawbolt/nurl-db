// nurl-db/src/verify.nu — operational health checks.

$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/engine.nu`
$ `nurl-db/src/page_engine.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_recovery.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/recovery.nu`
$ `nurl-db/src/stats.nu`
$ `nurl-db/src/env.nu`

pub : VerifyReport {
    b manifest_present
    b recoverable_tail
    i record_count
    i latest_checkpoint_lsn
    i wal_file_count
    i wal_bytes
    i database_count
    i key_count
    i page_count
    i overflow_pages
    i free_pages
    i retired_pages
    i page_file_bytes
}

@ __verify_manifest_file s home → !b NurlDbErr {
    : String path ( manifest_file_path home )
    ? ! ( file_exists ( string_data path ) ) {
        ( string_free path )
        ^ @ !b NurlDbErr { T F }
    } {}
    : !String IoErr read_r ( read_file ( string_data path ) )
    ( string_free path )
    ?? read_r {
        F _ → ^ @ !b NurlDbErr { F @ NurlDbErr { DbManifestMismatch } }
        T manifest → {
            : b ok & & & & & ( string_contains manifest `NURLDB-MANIFEST-1` ) ( string_contains manifest `engine=page-v2` ) ( string_contains manifest `durability=sync` ) ( string_contains manifest `page-size=4096` ) ( string_contains manifest `page-file=pages-v2.ndp` ) ( string_contains manifest `log-magic=NDB1` )
            : b state_ok | ( string_contains manifest `state=clean` ) ( string_contains manifest `state=dirty` )
            ( string_free manifest )
            ? & ok state_ok {
                ^ @ !b NurlDbErr { T T }
            } {}
            ^ @ !b NurlDbErr { F @ NurlDbErr { DbManifestMismatch } }
        }
    }
}

@ __verify_catalog_from_scan s home LogScanResult scan → !PageCatalog NurlDbErr {
    : !PageCatalog NurlDbErr cat_r ( page_recover_scan_with_home scan ( page_engine_default_page_size ) home T )
    ?? cat_r {
        F e → ^ @ !PageCatalog NurlDbErr { F e }
        T catalog → {
            : !v NurlDbErr structural ( page_catalog_verify catalog )
            ?? structural {
                F e → {
                    ( page_catalog_free catalog )
                    ^ @ !PageCatalog NurlDbErr { F e }
                }
                T _ → {}
            }
            : !v NurlDbErr policy ( page_catalog_verify_space_policy catalog )
            ?? policy {
                F e → {
                    ( page_catalog_free catalog )
                    ^ @ !PageCatalog NurlDbErr { F e }
                }
                T _ → ^ @ !PageCatalog NurlDbErr { T catalog }
            }
        }
    }
}

pub @ verify_home s home → !VerifyReport NurlDbErr {
    : !b NurlDbErr manifest_r ( __verify_manifest_file home )
    ?? manifest_r {
        F e → ^ @ !VerifyReport NurlDbErr { F e }
        T manifest_present → {
            : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
            ?? scan_r {
                F e → ^ @ !VerifyReport NurlDbErr { F e }
                T scan → {
                    : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_scan scan )
                    ?? info_r {
                        F e → {
                            ( log_scan_result_free scan )
                            ^ @ !VerifyReport NurlDbErr { F e }
                        }
                        T info → {
                            : !PageCatalog NurlDbErr cat_r ( __verify_catalog_from_scan home scan )
                            ?? cat_r {
                                F e → {
                                    ( log_scan_result_free scan )
                                    ^ @ !VerifyReport NurlDbErr { F e }
                                }
                                T catalog → {
                                    : !DbStats NurlDbErr stats_r ( stats_home home )
                                    ?? stats_r {
                                        F e → {
                                            ( page_catalog_free catalog )
                                            ( log_scan_result_free scan )
                                            ^ @ !VerifyReport NurlDbErr { F e }
                                        }
                                        T stats → {
                                            : b has_manifest manifest_present
                                            : b tail_recoverable == . scan partial_tail 0
                                            : VerifyReport report @ VerifyReport {
                                                has_manifest
                                                tail_recoverable
                                                . info record_count
                                                . info latest_checkpoint_lsn
                                                . stats wal_file_count
                                                . stats wal_bytes
                                                ( page_catalog_db_count catalog )
                                                ( page_catalog_record_count catalog )
                                                ( page_catalog_page_count catalog )
                                                ( page_catalog_overflow_page_count catalog )
                                                ( page_catalog_free_page_count catalog )
                                                ( page_catalog_retired_page_count catalog )
                                                . stats page_file_bytes
                                            }
                                            ( page_catalog_free catalog )
                                            ( log_scan_result_free scan )
                                            ^ @ !VerifyReport NurlDbErr { T report }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

pub @ env_verify Environment env → !VerifyReport NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    ? ( engine_is_page_v2 . . st config engine ) {
        : !v NurlDbErr live_structure ( page_catalog_verify . st page_catalog )
        ?? live_structure {
            F e → ^ @ !VerifyReport NurlDbErr { F e }
            T _ → {}
        }
        : !v NurlDbErr live_policy ( page_catalog_verify_space_policy . st page_catalog )
        ?? live_policy {
            F e → ^ @ !VerifyReport NurlDbErr { F e }
            T _ → {}
        }
    } {}
    ^ ( verify_home ( string_data . . st config home ) )
}
