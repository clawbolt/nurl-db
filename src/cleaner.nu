// nurl-db/src/cleaner.nu — conservative log space reclamation.

$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/recovery.nu`

pub : CleanerFileUtilization {
    i file_id
    i byte_count
    i live_bytes
    i obsolete_bytes
}

pub : CleanerStats {
    i files_before
    i files_after
    i bytes_before
    i bytes_after
    i files_removed
    i bytes_removed
    i obsolete_bytes
    i checkpoint_lsn
    i retained_log_files
    i page_file_bytes
    i free_pages
    i retired_pages
    i checkpoint_file
    i latest_log_file
}

@ __cleaner_file_utilization_from_scan RecoveryInfo info LogScanResult scan → !( Vec CleanerFileUtilization ) NurlDbErr {
    : ( Vec CleanerFileUtilization ) out ( vec_new [CleanerFileUtilization] )
    : i n ( vec_len [i] . scan file_ids )
    : ~ i k 0
    ~ < k n {
        : ?i id_opt ( vec_get [i] . scan file_ids k )
        : ?i size_opt ( vec_get [i] . scan file_sizes k )
        ?? id_opt {
            T file_id → {
                ?? size_opt {
                    T size → {
                        : ~ i live size
                        : ~ i obsolete 0
                        ? & > . info latest_checkpoint_lsn 0 < file_id . info latest_checkpoint_file {
                            = live 0
                            = obsolete size
                        } {}
                        ( vec_push [CleanerFileUtilization] out @ CleanerFileUtilization {
                            file_id
                            size
                            live
                            obsolete
                        } )
                    }
                    F _ → {
                        ( vec_free [CleanerFileUtilization] out )
                        ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    }
                }
            }
            F _ → {
                ( vec_free [CleanerFileUtilization] out )
                ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
        = k + k 1
    }
    ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { T out }
}

pub @ cleaner_file_utilization_home s home → !( Vec CleanerFileUtilization ) NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F e }
        T scan → {
            : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_scan scan )
            ?? info_r {
                F e → {
                    ( log_scan_result_free scan )
                    ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F e }
                }
                T info → {
                    : !( Vec CleanerFileUtilization ) NurlDbErr util_r ( __cleaner_file_utilization_from_scan info scan )
                    ( log_scan_result_free scan )
                    ^ util_r
                }
            }
        }
    }
}

@ __cleaner_obsolete_bytes_from_util ( Vec CleanerFileUtilization ) util → i {
    : ~ i total 0
    : i n ( vec_len [CleanerFileUtilization] util )
    : ~ i k 0
    ~ < k n {
        : ?CleanerFileUtilization got ( vec_get [CleanerFileUtilization] util k )
        ?? got {
            T u → = total + total . u obsolete_bytes
            F _ → {}
        }
        = k + k 1
    }
    ^ total
}

@ __cleaner_byte_count_from_util ( Vec CleanerFileUtilization ) util → i {
    : ~ i total 0
    : i n ( vec_len [CleanerFileUtilization] util )
    : ~ i k 0
    ~ < k n {
        : ?CleanerFileUtilization got ( vec_get [CleanerFileUtilization] util k )
        ?? got {
            T u → = total + total . u byte_count
            F _ → {}
        }
        = k + k 1
    }
    ^ total
}

@ __cleaner_retire_from_scan s home RecoveryInfo info LogScanResult scan i checkpoint_lsn → !CleanerStats NurlDbErr {
    ? <= checkpoint_lsn 0 {
        ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    ? != . info latest_checkpoint_lsn checkpoint_lsn {
        ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !( Vec CleanerFileUtilization ) NurlDbErr util_r ( __cleaner_file_utilization_from_scan info scan )
    ?? util_r {
        F e → ^ @ !CleanerStats NurlDbErr { F e }
        T util → {
            : i files_before ( vec_len [CleanerFileUtilization] util )
            : i bytes_before ( __cleaner_byte_count_from_util util )
            : i obsolete_bytes ( __cleaner_obsolete_bytes_from_util util )
            : ~ i files_removed 0
            : ~ i bytes_removed 0
            : ~ i k 0
            ~ < k files_before {
                : ?CleanerFileUtilization got ( vec_get [CleanerFileUtilization] util k )
                ?? got {
                    T u → {
                        ? < . u file_id . info latest_checkpoint_file {
                            ? ( fault_should_fail ( fault_cleaner_delete ) ) {
                                ( vec_free [CleanerFileUtilization] util )
                                ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbIo } }
                            } {}
                            : !v NurlDbErr del_r ( log_delete_file home . u file_id )
                            ?? del_r {
                                F e → {
                                    ( vec_free [CleanerFileUtilization] util )
                                    ^ @ !CleanerStats NurlDbErr { F e }
                                }
                                T _ → {
                                    = files_removed + files_removed 1
                                    = bytes_removed + bytes_removed . u byte_count
                                }
                            }
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free [CleanerFileUtilization] util )
            : !v IoErr sync_r ( dir_sync home )
            ?? sync_r { T _ → {} F _ → {} }
            ^ @ !CleanerStats NurlDbErr { T @ CleanerStats {
                files_before
                - files_before files_removed
                bytes_before
                - bytes_before bytes_removed
                files_removed
                bytes_removed
                obsolete_bytes
                checkpoint_lsn
                - files_before files_removed
                0
                0
                0
                . info latest_checkpoint_file
                . scan highest_file_id
            } }
        }
    }
}

pub @ cleaner_retire_before_checkpoint_lsn s home i checkpoint_lsn → !CleanerStats NurlDbErr {
    ? <= checkpoint_lsn 0 {
        ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !CleanerStats NurlDbErr { F e }
        T scan → {
            : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_scan scan )
            ?? info_r {
                F e → {
                    ( log_scan_result_free scan )
                    ^ @ !CleanerStats NurlDbErr { F e }
                }
                T info → {
                    : !CleanerStats NurlDbErr stats_r ( __cleaner_retire_from_scan home info scan checkpoint_lsn )
                    ( log_scan_result_free scan )
                    ^ stats_r
                }
            }
        }
    }
}
