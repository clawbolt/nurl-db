// nurl-db/src/recovery.nu — deterministic log recovery inspection helpers.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`

: RecoveryInfo {
    i record_count
    i latest_checkpoint_lsn
    i highest_commit_lsn
    i open_txn_count
    i latest_checkpoint_file
}

@ __active_find ( Vec i ) active i txn_id → ?i {
    : i n ( vec_len [i] active )
    : ~ i k 0
    ~ < k n {
        : ?i got ( vec_get [i] active k )
        ?? got {
            T id → { ? == id txn_id { ^ @ ?i { T k } } {} }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?i { F 0 }
}

@ __active_add ( Vec i ) active i txn_id → v {
    : ?i existing ( __active_find active txn_id )
    ?? existing {
        T _ → {}
        F _ → ( vec_push [i] active txn_id )
    }
}

@ __active_remove ( Vec i ) active i txn_id → v {
    : ?i idx_opt ( __active_find active txn_id )
    ?? idx_opt {
        T idx → {
            : ?i _ ( vec_remove [i] active idx )
        }
        F _ → {}
    }
}

@ recovery_inspect_home s home → !RecoveryInfo NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !RecoveryInfo NurlDbErr { F e }
        T scan → {
            : ( Vec i ) active ( vec_new [i] )
            : ~ i checkpoint_lsn 0
            : ~ i checkpoint_file -1
            : ~ i commit_lsn 0
            : i n ( vec_len [NdbRecord] . scan records )
            : ~ i k 0
            ~ < k n {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → {
                        ? & == . rec kind ( ndb_record_txn_begin ) > . rec txn_id 0 {
                            ( __active_add active . rec txn_id )
                        } {}
                        ? & == . rec kind ( ndb_record_commit ) > . rec txn_id 0 {
                            ? > . rec lsn commit_lsn { = commit_lsn . rec lsn } {}
                            ( __active_remove active . rec txn_id )
                        } {}
                        ? & == . rec kind ( ndb_record_abort ) > . rec txn_id 0 {
                            ( __active_remove active . rec txn_id )
                        } {}
                        ? == . rec kind ( ndb_record_checkpoint ) {
                            ? > . rec lsn checkpoint_lsn { = checkpoint_lsn . rec lsn } {}
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            : RecoveryInfo info @ RecoveryInfo {
                n
                checkpoint_lsn
                commit_lsn
                ( vec_len [i] active )
                checkpoint_file
            }
            ? > checkpoint_lsn 0 {
                : !i NurlDbErr file_r ( log_record_file_for_lsn home checkpoint_lsn )
                ?? file_r {
                    T fid → = . info latest_checkpoint_file fid
                    F e → {
                        ( vec_free [i] active )
                        ( log_scan_result_free scan )
                        ^ @ !RecoveryInfo NurlDbErr { F e }
                    }
                }
            } {}
            ( vec_free [i] active )
            ( log_scan_result_free scan )
            ^ @ !RecoveryInfo NurlDbErr { T info }
        }
    }
}
