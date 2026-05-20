// nurl-db/src/page_cleaner.nu — PageV2 cleaner preflight and stats.

$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/recovery.nu`
$ `nurl-db/src/cleaner.nu`
$ `nurl-db/src/page_file.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_recovery.nu`

@ __page_cleaner_page_file_bytes s home → !i NurlDbErr {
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

@ __page_cleaner_checkpoint_file LogScanResult scan i checkpoint_lsn → !i NurlDbErr {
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

pub @ page_cleaner_preflight_home s home PageCatalog catalog i checkpoint_lsn → !v NurlDbErr {
    ? <= checkpoint_lsn 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !v NurlDbErr live_verify ( page_catalog_verify catalog )
    ?? live_verify {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {}
    }
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !v NurlDbErr { F e }
        T scan → {
            : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_scan scan )
            ?? info_r {
                F e → {
                    ( log_scan_result_free scan )
                    ^ @ !v NurlDbErr { F e }
                }
                T info → {
                    ? != . info latest_checkpoint_lsn checkpoint_lsn {
                        ( log_scan_result_free scan )
                        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    } {}
                    : !i NurlDbErr cp_file_r ( __page_cleaner_checkpoint_file scan checkpoint_lsn )
                    ?? cp_file_r {
                        F e → {
                            ( log_scan_result_free scan )
                            ^ @ !v NurlDbErr { F e }
                        }
                        T checkpoint_file → {
                            ? != checkpoint_file . info latest_checkpoint_file {
                                ( log_scan_result_free scan )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            } {}
                            : !PageCatalog NurlDbErr recovered_r ( page_recover_scan_with_home scan ( page_catalog_page_size catalog ) home T )
                            ( log_scan_result_free scan )
                            ?? recovered_r {
                                F e → ^ @ !v NurlDbErr { F e }
                                T recovered → {
                                    : !v NurlDbErr recovered_verify ( page_catalog_verify recovered )
                                    ( page_catalog_free recovered )
                                    ?? recovered_verify {
                                        F e → ^ @ !v NurlDbErr { F e }
                                        T _ → ^ @ !v NurlDbErr { T 0 }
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

pub @ page_cleaner_clean_home s home PageCatalog catalog i checkpoint_lsn → !CleanerStats NurlDbErr {
    : !v NurlDbErr preflight_r ( page_cleaner_preflight_home home catalog checkpoint_lsn )
    ?? preflight_r {
        F e → ^ @ !CleanerStats NurlDbErr { F e }
        T _ → {
            : !i NurlDbErr page_bytes_r ( __page_cleaner_page_file_bytes home )
            ?? page_bytes_r {
                F e → ^ @ !CleanerStats NurlDbErr { F e }
                T page_bytes → {
                    : !CleanerStats NurlDbErr base_r ( cleaner_retire_before_checkpoint_lsn home checkpoint_lsn )
                    ?? base_r {
                        F e → ^ @ !CleanerStats NurlDbErr { F e }
                        T base → ^ @ !CleanerStats NurlDbErr { T @ CleanerStats {
                            . base files_before
                            . base files_after
                            . base bytes_before
                            . base bytes_after
                            . base files_removed
                            . base bytes_removed
                            . base obsolete_bytes
                            . base checkpoint_lsn
                            . base files_after
                            page_bytes
                            ( page_catalog_free_page_count catalog )
                            ( page_catalog_retired_page_count catalog )
                            . base checkpoint_file
                            . base latest_log_file
                        } }
                    }
                }
            }
        }
    }
}
