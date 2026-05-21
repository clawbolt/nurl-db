// nurl-db/src/page_recovery.nu — v2 checkpoint and WAL replay.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/txn.nu`
$ `nurl-db/src/page_catalog.nu`

: PageReplayTxn {
    i txn_id
    ( Vec TxnWrite ) writes
}

@ __page_replay_txn_free PageReplayTxn tx → v {
    ( txn_writes_clear . tx writes )
}

@ __page_replay_find ( Vec PageReplayTxn ) txns i txn_id → ?i {
    : i n ( vec_len [PageReplayTxn] txns )
    : ~ i k 0
    ~ < k n {
        : ?PageReplayTxn got ( vec_get [PageReplayTxn] txns k )
        ?? got {
            T tx → { ? == . tx txn_id txn_id { ^ @ ?i { T k } } {} }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?i { F 0 }
}

@ __page_replay_ensure ( Vec PageReplayTxn ) txns i txn_id → ( Vec TxnWrite ) {
    : ?i idx_opt ( __page_replay_find txns txn_id )
    ?? idx_opt {
        T idx → {
            : ?PageReplayTxn got ( vec_get [PageReplayTxn] txns idx )
            ?? got { T tx → ^ . tx writes F _ → {} }
        }
        F _ → {}
    }
    : ( Vec TxnWrite ) writes ( vec_new [TxnWrite] )
    ( vec_push [PageReplayTxn] txns @ PageReplayTxn { txn_id writes } )
    ^ writes
}

@ __page_replay_remove ( Vec PageReplayTxn ) txns i txn_id → ?PageReplayTxn {
    : ?i idx_opt ( __page_replay_find txns txn_id )
    ?? idx_opt {
        T idx → ^ ( vec_remove [PageReplayTxn] txns idx )
        F _ → {}
    }
    ^ @ ?PageReplayTxn { F @ PageReplayTxn { 0 ( vec_new [TxnWrite] ) } }
}

@ __page_apply_writes PageCatalog catalog ( Vec TxnWrite ) writes → !v NurlDbErr {
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? == . w kind ( txn_write_put_kind ) {
                    : !v NurlDbErr pr ( page_catalog_put catalog . w db_id . w key . w value )
                    ?? pr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
                } {}
                ? == . w kind ( txn_write_delete_kind ) {
                    : !b NurlDbErr dr ( page_catalog_delete catalog . w db_id . w key )
                    ?? dr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_replay_precheckpoint_txns LogScanResult scan i checkpoint_lsn ( Vec PageReplayTxn ) pending → !v NurlDbErr {
    : i n ( vec_len [NdbRecord] . scan records )
    : ~ i k 0
    ~ < k n {
        : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
        ?? got {
            T rec → {
                ? <= . rec lsn checkpoint_lsn {
                    ? & == . rec kind ( ndb_record_txn_begin ) > . rec txn_id 0 {
                        : ( Vec TxnWrite ) _ ( __page_replay_ensure pending . rec txn_id )
                    } {}
                    ? & == . rec kind ( ndb_record_put ) > . rec txn_id 0 {
                        : ?( Vec u ) key_opt ( format_payload_put_key . rec payload )
                        : ?( Vec u ) value_opt ( format_payload_put_value . rec payload )
                        : ~ b ok F
                        ?? key_opt {
                            T key → {
                                ?? value_opt {
                                    T value → {
                                        : ( Vec TxnWrite ) writes ( __page_replay_ensure pending . rec txn_id )
                                        ( txn_write_upsert_put writes . rec db_id key value )
                                        ( vec_free [u] value )
                                        = ok T
                                    }
                                    F empty_v → ( vec_free [u] empty_v )
                                }
                                ( vec_free [u] key )
                            }
                            F empty_k → {
                                ( vec_free [u] empty_k )
                                ?? value_opt { T value → ( vec_free [u] value ) F empty_v → ( vec_free [u] empty_v ) }
                            }
                        }
                        ? ! ok {
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        } {}
                    } {}
                    ? & == . rec kind ( ndb_record_delete ) > . rec txn_id 0 {
                        : ?( Vec u ) key_opt ( format_payload_delete_key . rec payload )
                        ?? key_opt {
                            T key → {
                                : ( Vec TxnWrite ) writes ( __page_replay_ensure pending . rec txn_id )
                                ( txn_write_upsert_delete writes . rec db_id key )
                                ( vec_free [u] key )
                            }
                            F empty_k → {
                                ( vec_free [u] empty_k )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            }
                        }
                    } {}
                    ? & == . rec kind ( ndb_record_commit ) > . rec txn_id 0 {
                        : ?PageReplayTxn tx_opt ( __page_replay_remove pending . rec txn_id )
                        ?? tx_opt {
                            T tx → ( __page_replay_txn_free tx )
                            F empty → ( __page_replay_txn_free empty )
                        }
                    } {}
                    ? & == . rec kind ( ndb_record_abort ) > . rec txn_id 0 {
                        : ?PageReplayTxn tx_opt ( __page_replay_remove pending . rec txn_id )
                        ?? tx_opt {
                            T tx → ( __page_replay_txn_free tx )
                            F empty → ( __page_replay_txn_free empty )
                        }
                    } {}
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ page_recovery_latest_checkpoint_index LogScanResult scan → i {
    : i n ( vec_len [NdbRecord] . scan records )
    : ~ i checkpoint_index -1
    : ~ i k 0
    ~ < k n {
        : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
        ?? got {
            T rec → {
                ? == . rec kind ( ndb_record_page_checkpoint ) {
                    = checkpoint_index k
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ checkpoint_index
}

@ __page_load_checkpoint_at PageCatalog catalog LogScanResult scan i checkpoint_index s home b has_home → !i NurlDbErr {
    ? < checkpoint_index 0 { ^ @ !i NurlDbErr { T 0 } } {}
    : ?NdbRecord checkpoint_rec ( vec_get [NdbRecord] . scan records checkpoint_index )
    ?? checkpoint_rec {
        T rec → {
            ? has_home {
                : !v NurlDbErr load_r ( page_catalog_load_payload_home catalog . rec payload home . rec lsn )
                ?? load_r {
                    F e → ^ @ !i NurlDbErr { F e }
                    T _ → ^ @ !i NurlDbErr { T . rec lsn }
                }
            } {
                : !v NurlDbErr load_r ( page_catalog_load_payload catalog . rec payload )
                ?? load_r {
                    F e → ^ @ !i NurlDbErr { F e }
                    T _ → ^ @ !i NurlDbErr { T . rec lsn }
                }
            }
        }
        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

@ page_recover_scan_with_home LogScanResult scan i page_size s home b has_home → !PageCatalog NurlDbErr {
    : !PageCatalog NurlDbErr cat_r ( page_catalog_new page_size )
    ?? cat_r {
        F e → ^ @ !PageCatalog NurlDbErr { F e }
        T catalog → {
            : ( Vec PageReplayTxn ) pending ( vec_new [PageReplayTxn] )
            : !i NurlDbErr checkpoint_r ( __page_load_checkpoint_at catalog scan ( page_recovery_latest_checkpoint_index scan ) home has_home )
            : ~ i checkpoint_lsn 0
            ?? checkpoint_r {
                F e → {
                    ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                    ( page_catalog_free catalog )
                    ^ @ !PageCatalog NurlDbErr { F e }
                }
                T lsn → = checkpoint_lsn lsn
            }
            : !v NurlDbErr pre_r ( __page_replay_precheckpoint_txns scan checkpoint_lsn pending )
            ?? pre_r {
                F e → {
                    ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                    ( page_catalog_free catalog )
                    ^ @ !PageCatalog NurlDbErr { F e }
                }
                T _ → {}
            }
            : i n ( vec_len [NdbRecord] . scan records )
            : ~ i k 0
            ~ < k n {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → {
                        ? > . rec lsn checkpoint_lsn {
                            ? >= . rec txn_id ( page_catalog_next_txn_id catalog ) {
                                ( page_catalog_set_next_txn_id catalog + . rec txn_id 1 )
                            } {}
                            ? == . rec kind ( ndb_record_db_create ) {
                                : ?i id_opt ( format_payload_db_create_id . rec payload )
                                : ?String name_opt ( format_payload_db_create_name . rec payload )
                                : ~ i db_id 0
                                : ~ String db_name ( string_new )
                                : ~ b ok_id F
                                : ~ b ok_name F
                                ?? id_opt { T id → { = db_id id = ok_id T } F _ → {} }
                                ?? name_opt {
                                    T name → {
                                        ( string_free db_name )
                                        = db_name name
                                        = ok_name T
                                    }
                                    F empty → ( string_free empty )
                                }
                                ? & ok_id ok_name {
                                    : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog db_id ( string_data db_name ) )
                                    ( string_free db_name )
                                    ?? ensure_r {
                                        F e → {
                                            ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                                            ( page_catalog_free catalog )
                                            ^ @ !PageCatalog NurlDbErr { F e }
                                        }
                                        T _ → {}
                                    }
                                } {
                                    ( string_free db_name )
                                    ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                                    ( page_catalog_free catalog )
                                    ^ @ !PageCatalog NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                }
                            } {}
                            ? & == . rec kind ( ndb_record_txn_begin ) > . rec txn_id 0 {
                                : ( Vec TxnWrite ) _ ( __page_replay_ensure pending . rec txn_id )
                            } {}
                            ? == . rec kind ( ndb_record_put ) {
                                : ?( Vec u ) key_opt ( format_payload_put_key . rec payload )
                                : ?( Vec u ) value_opt ( format_payload_put_value . rec payload )
                                : ~ b ok F
                                ?? key_opt {
                                    T key → {
                                        ?? value_opt {
                                            T value → {
                                                ? == . rec txn_id 0 {
                                                    : !v NurlDbErr pr ( page_catalog_put catalog . rec db_id key value )
                                                    ?? pr {
                                                        F e → {
                                                            ( vec_free [u] key )
                                                            ( vec_free [u] value )
                                                            ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                                                            ( page_catalog_free catalog )
                                                            ^ @ !PageCatalog NurlDbErr { F e }
                                                        }
                                                        T _ → {}
                                                    }
                                                } {
                                                    : ( Vec TxnWrite ) writes ( __page_replay_ensure pending . rec txn_id )
                                                    ( txn_write_upsert_put writes . rec db_id key value )
                                                }
                                                ( vec_free [u] value )
                                                = ok T
                                            }
                                            F empty_v → ( vec_free [u] empty_v )
                                        }
                                        ( vec_free [u] key )
                                    }
                                    F empty_k → {
                                        ( vec_free [u] empty_k )
                                        ?? value_opt { T value → ( vec_free [u] value ) F empty_v → ( vec_free [u] empty_v ) }
                                    }
                                }
                                ? ! ok {
                                    ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                                    ( page_catalog_free catalog )
                                    ^ @ !PageCatalog NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                } {}
                            } {}
                            ? == . rec kind ( ndb_record_delete ) {
                                : ?( Vec u ) key_opt ( format_payload_delete_key . rec payload )
                                ?? key_opt {
                                    T key → {
                                        ? == . rec txn_id 0 {
                                            : !b NurlDbErr dr ( page_catalog_delete catalog . rec db_id key )
                                            ?? dr {
                                                F e → {
                                                    ( vec_free [u] key )
                                                    ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                                                    ( page_catalog_free catalog )
                                                    ^ @ !PageCatalog NurlDbErr { F e }
                                                }
                                                T _ → {}
                                            }
                                        } {
                                            : ( Vec TxnWrite ) writes ( __page_replay_ensure pending . rec txn_id )
                                            ( txn_write_upsert_delete writes . rec db_id key )
                                        }
                                        ( vec_free [u] key )
                                    }
                                    F empty_k → {
                                        ( vec_free [u] empty_k )
                                        ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
                                        ( page_catalog_free catalog )
                                        ^ @ !PageCatalog NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                    }
                                }
                            } {}
                            ? & == . rec kind ( ndb_record_commit ) > . rec txn_id 0 {
                                : ?PageReplayTxn tx_opt ( __page_replay_remove pending . rec txn_id )
                                ?? tx_opt {
                                    T tx → {
                                        : !v NurlDbErr ar ( __page_apply_writes catalog . tx writes )
                                        ?? ar {
                                            F e → {
                                                ( __page_replay_txn_free tx )
                                                ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn rt → v { ( __page_replay_txn_free rt ) } )
                                                ( page_catalog_free catalog )
                                                ^ @ !PageCatalog NurlDbErr { F e }
                                            }
                                            T _ → {}
                                        }
                                        ( __page_replay_txn_free tx )
                                    }
                                    F empty → ( __page_replay_txn_free empty )
                                }
                            } {}
                            ? & == . rec kind ( ndb_record_abort ) > . rec txn_id 0 {
                                : ?PageReplayTxn tx_opt ( __page_replay_remove pending . rec txn_id )
                                ?? tx_opt {
                                    T tx → ( __page_replay_txn_free tx )
                                    F empty → ( __page_replay_txn_free empty )
                                }
                            } {}
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free_with [PageReplayTxn] pending \ PageReplayTxn tx → v { ( __page_replay_txn_free tx ) } )
            : !v NurlDbErr verify_r ( page_catalog_verify catalog )
            ?? verify_r {
                F e → {
                    ( page_catalog_free catalog )
                    ^ @ !PageCatalog NurlDbErr { F e }
                }
                T _ → {}
            }
            ^ @ !PageCatalog NurlDbErr { T catalog }
        }
    }
}

@ page_recover_scan LogScanResult scan i page_size → !PageCatalog NurlDbErr {
    ^ ( page_recover_scan_with_home scan page_size `` F )
}

@ page_recover_home s home i page_size → !PageCatalog NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !PageCatalog NurlDbErr { F e }
        T scan → {
            : !PageCatalog NurlDbErr recovered ( page_recover_scan_with_home scan page_size home T )
            ( log_scan_result_free scan )
            ^ recovered
        }
    }
}
