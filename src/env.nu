// nurl-db/src/env.nu — environment and named database catalog.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/engine.nu`
$ `nurl-db/src/read_result.nu`
$ `nurl-db/src/env_registry.nu`
$ `nurl-db/src/env_lock.nu`
$ `nurl-db/src/manifest.nu`
$ `nurl-db/src/production_profile.nu`
$ `nurl-db/src/legacy_engine.nu`
$ `nurl-db/src/page_engine.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_cleaner.nu`
$ `nurl-db/src/page_btree.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/tree.nu`
$ `nurl-db/src/lock.nu`
$ `nurl-db/src/txn.nu`
$ `nurl-db/src/txn_runtime.nu`
$ `nurl-db/src/recovery.nu`
$ `nurl-db/src/cleaner.nu`

: ReplayTxn {
    i txn_id
    ( Vec TxnWrite ) writes
}

: EnvState {
    EnvConfig config
    LogManager log
    ( Vec LegacyDbEntry ) catalog
    ( Vec LegacyDbStore ) stores
    PageCatalog page_catalog
    LockTable locks
    i next_db_id
    i next_txn_id
    i open_databases
    i open_transactions
    i open_cursors
    b recovery_required
    EnvOwnerLock owner_lock
}

: Environment { s ctl }

: DatabaseState {
    s env
    i id
    String name
}

: Database { s ctl }

@ __replay_txn_free ReplayTxn tx → v {
    ( txn_writes_clear . tx writes )
}

@ __apply_put *EnvState st i db_id ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_engine_apply_put . st page_catalog db_id key value )
    } {}
    ^ ( legacy_apply_put . st stores db_id key value )
}

@ __apply_delete *EnvState st i db_id ( Vec u ) key → !b NurlDbErr {
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_engine_apply_delete . st page_catalog db_id key )
    } {}
    ^ ( legacy_apply_delete . st stores db_id key )
}

@ __replay_find ( Vec ReplayTxn ) txns i txn_id → ?i {
    : i n ( vec_len [ReplayTxn] txns )
    : ~ i k 0
    ~ < k n {
        : ?ReplayTxn got ( vec_get [ReplayTxn] txns k )
        ?? got {
            T tx → {
                ? == . tx txn_id txn_id { ^ @ ?i { T k } } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?i { F 0 }
}

@ __replay_ensure ( Vec ReplayTxn ) txns i txn_id → ( Vec TxnWrite ) {
    : ?i idx_opt ( __replay_find txns txn_id )
    ?? idx_opt {
        T idx → {
            : ?ReplayTxn got ( vec_get [ReplayTxn] txns idx )
            ?? got {
                T tx → ^ . tx writes
                F _ → {}
            }
        }
        F _ → {}
    }
    : ( Vec TxnWrite ) writes ( vec_new [TxnWrite] )
    ( vec_push [ReplayTxn] txns @ ReplayTxn { txn_id writes } )
    ^ writes
}

@ __replay_remove ( Vec ReplayTxn ) txns i txn_id → ?ReplayTxn {
    : ?i idx_opt ( __replay_find txns txn_id )
    ?? idx_opt {
        T idx → ^ ( vec_remove [ReplayTxn] txns idx )
        F _ → {}
    }
    ^ @ ?ReplayTxn { F @ ReplayTxn { 0 ( vec_new [TxnWrite] ) } }
}

@ __apply_writes *EnvState st ( Vec TxnWrite ) writes → !v NurlDbErr {
    ? ( fault_should_fail ( fault_commit_apply ) ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? == . w kind ( txn_write_put_kind ) {
                    : !v NurlDbErr pr ( __apply_put st . w db_id . w key . w value )
                    ?? pr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
                } {}
                ? == . w kind ( txn_write_delete_kind ) {
                    : !b NurlDbErr dr ( __apply_delete st . w db_id . w key )
                    ?? dr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ __env_recovery_required *EnvState st → !v NurlDbErr {
    ? . st recovery_required {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_v2_production_key_bounds *EnvState st ( Vec u ) key → !v NurlDbErr {
    ^ ( production_profile_check_key . st config key )
}

@ __page_v2_production_put_bounds *EnvState st i db_id ( Vec TxnWrite ) writes ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    ? ! ( production_profile_applies . st config ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    : i projected ( page_engine_projected_count_after_put . st page_catalog db_id writes key )
    ^ ( production_profile_check_put . st config key value projected )
}

@ __txn_close_after_commit_apply_failure *EnvState env *TransactionState txs → v {
    = . env recovery_required T
    ( txn_runtime_close_after_commit_apply_failure . env locks txs )
}

@ __checkpoint_payload *EnvState st → !( Vec u ) NurlDbErr {
    : i db_count ( vec_len [LegacyDbEntry] . st catalog )
    : ( Vec u ) out ( vec_with_cap [u] 128 )
    ( bytes_push_u64_be out # u64 . st next_db_id )
    ( bytes_push_u64_be out # u64 . st next_txn_id )
    ( bytes_push_u32_be out # u32 db_count )
    : ~ i k 0
    ~ < k db_count {
        : ?LegacyDbEntry db_opt ( vec_get [LegacyDbEntry] . st catalog k )
        ?? db_opt {
            T db → {
                : ( Vec u ) name_bytes ( bytes_from_str ( string_data . db name ) )
                : ?Tree tree_opt ( legacy_store_find . st stores . db id )
                ?? tree_opt {
                    T tree → {
                        ( bytes_push_u64_be out # u64 . db id )
                        ( bytes_push_u32_be out # u32 ( vec_len [u] name_bytes ) )
                        ( vec_extend [u] out name_bytes )
                        : i n ( tree_len tree )
                        ( bytes_push_u32_be out # u32 n )
                        : ~ i j 0
                        ~ < j n {
                            : ?( Vec u ) key_opt ( tree_key_at tree j )
                            : ?( Vec u ) val_opt ( tree_value_at tree j )
                            ?? key_opt {
                                T key → {
                                    ?? val_opt {
                                        T value → {
                                            ( bytes_push_u32_be out # u32 ( vec_len [u] key ) )
                                            ( vec_extend [u] out key )
                                            ( bytes_push_u32_be out # u32 ( vec_len [u] value ) )
                                            ( vec_extend [u] out value )
                                            ( vec_free [u] value )
                                        }
                                        F empty_v → {
                                            ( vec_free [u] key )
                                            ( vec_free [u] empty_v )
                                            ( vec_free [u] name_bytes )
                                            ( vec_free [u] out )
                                            ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                        }
                                    }
                                    ( vec_free [u] key )
                                }
                                F empty_k → {
                                    ( vec_free [u] empty_k )
                                    ?? val_opt { T value → ( vec_free [u] value ) F empty_v → ( vec_free [u] empty_v ) }
                                    ( vec_free [u] name_bytes )
                                    ( vec_free [u] out )
                                    ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                }
                            }
                            = j + j 1
                        }
                    }
                    F _ → {
                        ( vec_free [u] name_bytes )
                        ( vec_free [u] out )
                        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    }
                }
                ( vec_free [u] name_bytes )
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !( Vec u ) NurlDbErr { T out }
}

@ __checkpoint_load *EnvState st ( Vec u ) payload → !v NurlDbErr {
    : ~ i off 0
    : ?u64 next_db_opt ( bytes_read_u64_be payload off )
    ?? next_db_opt {
        T x → { = . st next_db_id # i x = off + off 8 }
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
    : ?u64 next_txn_opt ( bytes_read_u64_be payload off )
    ?? next_txn_opt {
        T x → { = . st next_txn_id # i x = off + off 8 }
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
    : ?u32 db_count_opt ( bytes_read_u32_be payload off )
    : ~ i db_count 0
    ?? db_count_opt {
        T x → { = db_count # i x = off + off 4 }
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
    : ~ i k 0
    ~ < k db_count {
        : ?u64 db_id_opt ( bytes_read_u64_be payload off )
        : ~ i db_id 0
        ?? db_id_opt {
            T x → { = db_id # i x = off + off 8 }
            F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        }
        : ?u32 name_len_opt ( bytes_read_u32_be payload off )
        : ~ i name_len 0
        ?? name_len_opt {
            T x → { = name_len # i x = off + off 4 }
            F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        }
        ? > + off name_len ( vec_len [u] payload ) {
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        } {}
        : ( Vec u ) name_bytes ( bytes_slice payload off + off name_len )
        : String name ( bytes_to_str name_bytes )
        ( vec_free [u] name_bytes )
        = off + off name_len
        : !v NurlDbErr add_r ( legacy_catalog_add . st catalog db_id ( string_data name ) )
        ?? add_r {
            F e → {
                ( string_free name )
                ^ @ !v NurlDbErr { F e }
            }
            T _ → {}
        }
        : Tree tree ( legacy_store_ensure . st stores db_id )
        ( string_free name )
        : ?u32 entry_count_opt ( bytes_read_u32_be payload off )
        : ~ i entry_count 0
        ?? entry_count_opt {
            T x → { = entry_count # i x = off + off 4 }
            F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        }
        : ~ i j 0
        ~ < j entry_count {
            : ?u32 key_len_opt ( bytes_read_u32_be payload off )
            : ~ i key_len 0
            ?? key_len_opt {
                T x → { = key_len # i x = off + off 4 }
                F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
            ? > + off key_len ( vec_len [u] payload ) {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            : ( Vec u ) key ( bytes_slice payload off + off key_len )
            = off + off key_len
            : ?u32 value_len_opt ( bytes_read_u32_be payload off )
            : ~ i value_len 0
            ?? value_len_opt {
                T x → { = value_len # i x = off + off 4 }
                F _ → {
                    ( vec_free [u] key )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                }
            }
            ? > + off value_len ( vec_len [u] payload ) {
                ( vec_free [u] key )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            : ( Vec u ) value ( bytes_slice payload off + off value_len )
            = off + off value_len
            ( tree_put tree key value )
            ( vec_free [u] key )
            ( vec_free [u] value )
            = j + j 1
        }
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __catalog_latest_checkpoint_index LogScanResult scan → i {
    : i n ( vec_len [NdbRecord] . scan records )
    : ~ i checkpoint_index -1
    : ~ i k 0
    ~ < k n {
        : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
        ?? got {
            T rec → {
                ? == . rec kind ( ndb_record_checkpoint ) {
                    = checkpoint_index k
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ checkpoint_index
}

@ __catalog_load_checkpoint_at *EnvState st LogScanResult scan i checkpoint_index → !i NurlDbErr {
    ? < checkpoint_index 0 {
        ^ @ !i NurlDbErr { T 0 }
    } {}
    : ?NdbRecord checkpoint_rec ( vec_get [NdbRecord] . scan records checkpoint_index )
    ?? checkpoint_rec {
        T rec → {
            : !v NurlDbErr cp_r ( __checkpoint_load st . rec payload )
            ?? cp_r {
                F e → ^ @ !i NurlDbErr { F e }
                T _ → ^ @ !i NurlDbErr { T . rec lsn }
            }
        }
        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

@ __catalog_replay *EnvState st → !v NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home ( string_data . . st config home ) )
    ?? scan_r {
        F e → ^ @ !v NurlDbErr { F e }
        T scan → {
            : ( Vec ReplayTxn ) pending ( vec_new [ReplayTxn] )
            : i n ( vec_len [NdbRecord] . scan records )
            : !i NurlDbErr checkpoint_r ( __catalog_load_checkpoint_at st scan ( __catalog_latest_checkpoint_index scan ) )
            : ~ i checkpoint_lsn 0
            ?? checkpoint_r {
                F e → {
                    ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                    ( log_scan_result_free scan )
                    ^ @ !v NurlDbErr { F e }
                }
                T lsn → = checkpoint_lsn lsn
            }
            : ~ i k 0
            ~ < k n {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → {
                        ? > . rec lsn checkpoint_lsn {
                        ? >= . rec txn_id . st next_txn_id { = . st next_txn_id + . rec txn_id 1 } {}
                        ? == . rec kind ( ndb_record_db_create ) {
                            : ?i id_opt ( format_payload_db_create_id . rec payload )
                            : ?String name_opt ( format_payload_db_create_name . rec payload )
                            : ~ i db_id 0
                            : ~ String db_name ( string_new )
                            : ~ b ok_id F
                            : ~ b ok_name F
                            ?? id_opt { T id → { = db_id id = ok_id T } F _ → {} }
                            ?? name_opt {
                                T nm → {
                                    ( string_free db_name )
                                    = db_name nm
                                    = ok_name T
                                }
                                F empty → ( string_free empty )
                            }
                            ? & ok_id ok_name {
                                : !v NurlDbErr add_r ( legacy_catalog_add . st catalog db_id ( string_data db_name ) )
                                ?? add_r {
                                    F e → {
                                        ( string_free db_name )
                                        ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                                        ( log_scan_result_free scan )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                                : Tree _ ( legacy_store_ensure . st stores db_id )
                                ? >= db_id . st next_db_id { = . st next_db_id + db_id 1 } {}
                            } {
                                ( string_free db_name )
                                ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                                ( log_scan_result_free scan )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            }
                            ( string_free db_name )
                        } {}
                        ? & == . rec kind ( ndb_record_txn_begin ) > . rec txn_id 0 {
                            : ( Vec TxnWrite ) _ ( __replay_ensure pending . rec txn_id )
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
                                                : !v NurlDbErr pr ( __apply_put st . rec db_id key value )
                                                ?? pr {
                                                    F e → {
                                                        ( vec_free [u] key )
                                                        ( vec_free [u] value )
                                                        ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                                                        ( log_scan_result_free scan )
                                                        ^ @ !v NurlDbErr { F e }
                                                    }
                                                    T _ → {}
                                                }
                                            } {
                                                : ( Vec TxnWrite ) writes ( __replay_ensure pending . rec txn_id )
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
                                    ?? value_opt {
                                        T value → ( vec_free [u] value )
                                        F empty_v → ( vec_free [u] empty_v )
                                    }
                                }
                            }
                            ? ! ok {
                                ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                                ( log_scan_result_free scan )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            } {}
                        } {}
                        ? == . rec kind ( ndb_record_delete ) {
                            : ?( Vec u ) key_opt ( format_payload_delete_key . rec payload )
                            ?? key_opt {
                                T key → {
                                    ? == . rec txn_id 0 {
                                        : !b NurlDbErr dr ( __apply_delete st . rec db_id key )
                                        ?? dr {
                                            F e → {
                                                ( vec_free [u] key )
                                                ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                                                ( log_scan_result_free scan )
                                                ^ @ !v NurlDbErr { F e }
                                            }
                                            T _ → {}
                                        }
                                    } {
                                        : ( Vec TxnWrite ) writes ( __replay_ensure pending . rec txn_id )
                                        ( txn_write_upsert_delete writes . rec db_id key )
                                    }
                                    ( vec_free [u] key )
                                }
                                F empty_k → {
                                    ( vec_free [u] empty_k )
                                    ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
                                    ( log_scan_result_free scan )
                                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                }
                            }
                        } {}
                        ? & == . rec kind ( ndb_record_commit ) > . rec txn_id 0 {
                            : ?ReplayTxn tx_opt ( __replay_remove pending . rec txn_id )
                            ?? tx_opt {
                                T tx → {
                                    : !v NurlDbErr ar ( __apply_writes st . tx writes )
                                    ?? ar {
                                        F e → {
                                            ( __replay_txn_free tx )
                                            ( vec_free_with [ReplayTxn] pending \ ReplayTxn rt → v { ( __replay_txn_free rt ) } )
                                            ( log_scan_result_free scan )
                                            ^ @ !v NurlDbErr { F e }
                                        }
                                        T _ → {}
                                    }
                                    ( __replay_txn_free tx )
                                }
                                F empty → ( __replay_txn_free empty )
                            }
                            ? >= . rec txn_id . st next_txn_id { = . st next_txn_id + . rec txn_id 1 } {}
                        } {}
                        ? & == . rec kind ( ndb_record_abort ) > . rec txn_id 0 {
                            : ?ReplayTxn tx_opt ( __replay_remove pending . rec txn_id )
                            ?? tx_opt {
                                T tx → ( __replay_txn_free tx )
                                F empty → ( __replay_txn_free empty )
                            }
                            ? >= . rec txn_id . st next_txn_id { = . st next_txn_id + . rec txn_id 1 } {}
                        } {}
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free_with [ReplayTxn] pending \ ReplayTxn tx → v { ( __replay_txn_free tx ) } )
            ( log_scan_result_free scan )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ __database_new s env_ctl i id s name → Database {
    : *EnvState env # *EnvState env_ctl
    = . env open_databases + . env open_databases 1
    : *DatabaseState db # *DatabaseState ( nurl_alloc Z DatabaseState )
    = . db env env_ctl
    = . db id id
    = . db name ( string_from name )
    ^ @ Database { # s db }
}

@ env_open EnvConfig cfg → !Environment NurlDbErr {
    : s home ( string_data . cfg home )
    : !v NurlDbErr reg_r ( __env_registry_register home )
    ?? reg_r {
        F e → ^ @ !Environment NurlDbErr { F e }
        T _ → {
            : ~ EnvOwnerLock owner_lock ( env_owner_lock_none )
            ? . cfg production {
                : !EnvOwnerLock NurlDbErr lock_r ( env_owner_lock_acquire home )
                ?? lock_r {
                    F e → {
                        ( __env_registry_unregister home )
                        ^ @ !Environment NurlDbErr { F e }
                    }
                    T lock → {
                        = owner_lock lock
                        : !v NurlDbErr manifest_r ( manifest_validate_or_create cfg )
                        ?? manifest_r {
                            F e → {
                                ( env_owner_lock_release owner_lock )
                                ( __env_registry_unregister home )
                                ^ @ !Environment NurlDbErr { F e }
                            }
                            T _ → {}
                        }
                    }
                }
            } {}
            : !LogManager NurlDbErr log_r ( log_open cfg )
            ?? log_r {
                F e → {
                    ( env_owner_lock_release owner_lock )
                    ( __env_registry_unregister home )
                    ^ @ !Environment NurlDbErr { F e }
                }
                T log → {
                    : *EnvState st # *EnvState ( nurl_alloc Z EnvState )
                    : EnvConfig cfg_copy ( env_config_default home )
                    = . cfg_copy log_file_max . cfg log_file_max
                    = . cfg_copy durability . cfg durability
                    = . cfg_copy engine . cfg engine
                    = . cfg_copy production . cfg production
                    = . st config cfg_copy
                    = . st log log
                    = . st catalog ( vec_new [LegacyDbEntry] )
                    = . st stores ( vec_new [LegacyDbStore] )
                    : ~ PageCatalog page_catalog @ PageCatalog { `0` }
                    : ~ b page_catalog_ok F
                    : ~ NurlDbErr page_catalog_err @ NurlDbErr { DbBadFormat }
                    ? ( engine_is_page_v2 . cfg engine ) {
                        : !PageCatalog NurlDbErr recovered_r ( page_engine_recover_home home ( page_engine_default_page_size ) )
                        ?? recovered_r {
                            T catalog → {
                                = page_catalog catalog
                                = page_catalog_ok T
                            }
                            F e → = page_catalog_err e
                        }
                    } {
                        : !PageCatalog NurlDbErr catalog_r ( page_engine_new_catalog )
                        ?? catalog_r {
                            T catalog → {
                                = page_catalog catalog
                                = page_catalog_ok T
                            }
                            F e → = page_catalog_err e
                        }
                    }
                    ? ! page_catalog_ok {
                        ( log_close log )
                        ( env_owner_lock_release owner_lock )
                        ( __env_registry_unregister ( string_data . . st config home ) )
                        ( env_config_free . st config )
                        ( vec_free_with [LegacyDbEntry] . st catalog \ LegacyDbEntry e → v { ( legacy_db_entry_free e ) } )
                        ( vec_free_with [LegacyDbStore] . st stores \ LegacyDbStore s → v { ( legacy_db_store_free s ) } )
                        ( nurl_free # s st )
                        ^ @ !Environment NurlDbErr { F page_catalog_err }
                    } {}
                    = . st page_catalog page_catalog
                    = . st locks ( lock_table_new )
                    = . st next_db_id 1
                    = . st next_txn_id 1
                    = . st open_databases 0
                    = . st open_transactions 0
                    = . st open_cursors 0
                    = . st recovery_required F
                    = . st owner_lock owner_lock
                    ? ( engine_is_page_v2 . cfg engine ) {
                        = . st next_db_id ( page_engine_next_db_id . st page_catalog )
                        = . st next_txn_id ( page_engine_next_txn_id . st page_catalog )
                        ^ @ !Environment NurlDbErr { T @ Environment { # s st } }
                    } {}
                    : !v NurlDbErr replay_r ( __catalog_replay st )
                    ?? replay_r {
                        T _ → ^ @ !Environment NurlDbErr { T @ Environment { # s st } }
                        F e → {
                            ( log_close log )
                            ( env_owner_lock_release . st owner_lock )
                            ( __env_registry_unregister ( string_data . . st config home ) )
                            ( env_config_free . st config )
                            ( vec_free_with [LegacyDbEntry] . st catalog \ LegacyDbEntry e → v { ( legacy_db_entry_free e ) } )
                            ( vec_free_with [LegacyDbStore] . st stores \ LegacyDbStore s → v { ( legacy_db_store_free s ) } )
                            ( page_catalog_free . st page_catalog )
                            ( lock_table_free . st locks )
                            ( nurl_free # s st )
                            ^ @ !Environment NurlDbErr { F e }
                        }
                    }
                }
            }
        }
    }
}

@ env_close Environment env → !v NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    ? | > . st open_databases 0 | > . st open_transactions 0 > . st open_cursors 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbHandleOpen } }
    } {}
    : !v NurlDbErr close_r ( log_close_keep_state . st log )
    ?? close_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            ? & . . st config production ! . st recovery_required {
                : !v NurlDbErr clean_r ( manifest_write_state . st config `clean` )
                ?? clean_r {
                    T _ → {}
                    F _ → {}
                }
            } {}
            : !v NurlDbErr lock_release_r ( env_owner_lock_release . st owner_lock )
            ?? lock_release_r {
                F e → ^ @ !v NurlDbErr { F e }
                T _ → {}
            }
            ( log_free_closed . st log )
            ( __env_registry_unregister ( string_data . . st config home ) )
            ( env_config_free . st config )
            ( vec_free_with [LegacyDbEntry] . st catalog \ LegacyDbEntry e → v { ( legacy_db_entry_free e ) } )
            ( vec_free_with [LegacyDbStore] . st stores \ LegacyDbStore s → v { ( legacy_db_store_free s ) } )
            ( page_catalog_free . st page_catalog )
            ( lock_table_free . st locks )
            ( nurl_free . env ctl )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ env_checkpoint Environment env → !i NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : !v NurlDbErr rr ( __env_recovery_required st )
    ?? rr { F e → ^ @ !i NurlDbErr { F e } T _ → {} }
    ? > ( lock_count . st locks ) 0 {
        ^ @ !i NurlDbErr { F @ NurlDbErr { DbLockConflict } }
    } {}
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_engine_checkpoint_home . st page_catalog . st log ( string_data . . st config home ) . st next_txn_id )
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __checkpoint_payload st )
    ?? payload_r {
        F e → ^ @ !i NurlDbErr { F e }
        T payload → {
            : !i NurlDbErr append_r ( log_append_record . st log ( ndb_record_checkpoint ) 0 0 payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → ^ @ !i NurlDbErr { F e }
                T lsn → {
                    : !v NurlDbErr sync_r ( log_checkpoint_sync . st log )
                    ?? sync_r {
                        F e → ^ @ !i NurlDbErr { F e }
                        T _ → ^ @ !i NurlDbErr { T lsn }
                    }
                }
            }
        }
    }
}

@ env_clean Environment env → !CleanerStats NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : !i NurlDbErr checkpoint_r ( env_checkpoint env )
    ?? checkpoint_r {
        F e → ^ @ !CleanerStats NurlDbErr { F e }
        T checkpoint_lsn → {
            ? ( engine_is_page_v2 . . st config engine ) {
                ^ ( page_engine_clean_home ( string_data . . st config home ) . st page_catalog checkpoint_lsn )
            } {}
            ^ ( cleaner_retire_before_checkpoint_lsn ( string_data . . st config home ) checkpoint_lsn )
        }
    }
}

@ env_open_database Environment env s name → !Database NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : !v NurlDbErr rr ( __env_recovery_required st )
    ?? rr { F e → ^ @ !Database NurlDbErr { F e } T _ → {} }
    ? ( engine_is_page_v2 . . st config engine ) {
        : !i NurlDbErr open_r ( page_engine_open_database . st page_catalog . st log name )
        ?? open_r {
            F e → {
                ?? e {
                    DbRecoveryRequired → {
                        = . st recovery_required T
                        ^ @ !Database NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                    }
                    _ → ^ @ !Database NurlDbErr { F e }
                }
            }
            T id → {
                = . st next_db_id ( page_engine_next_db_id . st page_catalog )
                ^ @ !Database NurlDbErr { T ( __database_new . env ctl id name ) }
            }
        }
    } {}
    : ?LegacyDbEntry found ( legacy_catalog_find . st catalog name )
    ?? found {
        T e → ^ @ !Database NurlDbErr { T ( __database_new . env ctl . e id ( string_data . e name ) ) }
        F empty → {
            ( string_free . empty name )
            : i id . st next_db_id
            : ( Vec u ) payload ( format_payload_db_create id name )
            : !i NurlDbErr append_r ( log_append_record . st log ( ndb_record_db_create ) 0 id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → {
                    ?? e {
                        DbDurabilityAmbiguous → {
                            = . st recovery_required T
                            ^ @ !Database NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                        }
                        _ → ^ @ !Database NurlDbErr { F e }
                    }
                }
                T _ → {
                    : !v NurlDbErr add_r ( legacy_catalog_add . st catalog id name )
                    ?? add_r {
                        F e → ^ @ !Database NurlDbErr { F e }
                        T _ → {}
                    }
                    : Tree _ ( legacy_store_ensure . st stores id )
                    = . st next_db_id + . st next_db_id 1
                    ^ @ !Database NurlDbErr { T ( __database_new . env ctl id name ) }
                }
            }
        }
    }
}

@ database_id Database db → i {
    : *DatabaseState st # *DatabaseState . db ctl
    ^ . st id
}

@ database_free Database db → v {
    : *DatabaseState st # *DatabaseState . db ctl
    : *EnvState env # *EnvState . st env
    ? > . env open_databases 0 {
        = . env open_databases - . env open_databases 1
    } {}
    ( string_free . st name )
    ( nurl_free . db ctl )
}

@ __database_env_ctl Database db → s {
    : *DatabaseState st # *DatabaseState . db ctl
    ^ . st env
}

@ __env_cursor_opened s env_ctl → v {
    : *EnvState env # *EnvState env_ctl
    = . env open_cursors + . env open_cursors 1
}

@ __env_cursor_closed s env_ctl → v {
    : *EnvState env # *EnvState env_ctl
    ? > . env open_cursors 0 {
        = . env open_cursors - . env open_cursors 1
    } {}
}

@ __database_tree Database db → ?Tree {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    ^ ( legacy_store_find . env stores . dbs id )
}

@ __database_is_page_v2 Database db → b {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    ^ ( engine_is_page_v2 . . env config engine )
}

@ __database_page_tree Database db → ?PageBtree {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    ^ ( page_catalog_tree . env page_catalog . dbs id )
}

@ transaction_begin Environment env → !Transaction NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : !v NurlDbErr rr ( __env_recovery_required st )
    ?? rr { F e → ^ @ !Transaction NurlDbErr { F e } T _ → {} }
    : i txn_id . st next_txn_id
    : ( Vec u ) empty ( format_payload_empty )
    : !i NurlDbErr append_r ( log_append_record . st log ( ndb_record_txn_begin ) txn_id 0 empty )
    ( vec_free [u] empty )
    ?? append_r {
        F e → ^ @ !Transaction NurlDbErr { F e }
        T _ → {
            = . st next_txn_id + . st next_txn_id 1
            : *TransactionState tx # *TransactionState ( nurl_alloc Z TransactionState )
            = . tx env . env ctl
            = . tx id txn_id
            = . tx active T
            = . tx writes ( vec_new [TxnWrite] )
            = . st open_transactions + . st open_transactions 1
            ^ @ !Transaction NurlDbErr { T @ Transaction { # s tx } }
        }
    }
}

@ transaction_put Transaction tx Database db ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : *TransactionState txs ( txn_runtime_state tx )
    : !v NurlDbErr active_r ( txn_runtime_require_active txs )
    ?? active_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : *DatabaseState dbs # *DatabaseState . db ctl
    ? != . txs env . dbs env { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : *EnvState env # *EnvState . txs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr bounds_r ( __page_v2_production_put_bounds env . dbs id . txs writes key value )
    ?? bounds_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr lock_r ( txn_runtime_acquire_write_lock . env locks txs . dbs id key )
    ?? lock_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : ( Vec u ) payload ( format_payload_put key value )
            : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_put ) . txs id . dbs id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → {
                    ( txn_runtime_close_after_append_failure . env locks txs )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {
                    ( txn_write_upsert_put . txs writes . dbs id key value )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ transaction_delete Transaction tx Database db ( Vec u ) key → !v NurlDbErr {
    : *TransactionState txs ( txn_runtime_state tx )
    : !v NurlDbErr active_r ( txn_runtime_require_active txs )
    ?? active_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : *DatabaseState dbs # *DatabaseState . db ctl
    ? != . txs env . dbs env { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : *EnvState env # *EnvState . txs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr bounds_r ( __page_v2_production_key_bounds env key )
    ?? bounds_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr lock_r ( txn_runtime_acquire_write_lock . env locks txs . dbs id key )
    ?? lock_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : ( Vec u ) payload ( format_payload_delete key )
            : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_delete ) . txs id . dbs id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → {
                    ( txn_runtime_close_after_append_failure . env locks txs )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {
                    ( txn_write_upsert_delete . txs writes . dbs id key )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ transaction_get Transaction tx Database db ( Vec u ) key → ?( Vec u ) {
    : *TransactionState txs ( txn_runtime_state tx )
    : *DatabaseState dbs # *DatabaseState . db ctl
    ? | ! . txs active != . txs env . dbs env {
        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    } {}
    : ?i idx_opt ( txn_write_find . txs writes . dbs id key )
    ?? idx_opt {
        T idx → {
            : ?TxnWrite got ( vec_get [TxnWrite] . txs writes idx )
            ?? got {
                T w → {
                    ? == . w kind ( txn_write_put_kind ) {
                        ^ @ ?( Vec u ) { T ( bytes_clone . w value ) }
                    } {}
                    ? == . w kind ( txn_write_delete_kind ) {
                        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
                    } {}
                }
                F _ → {}
            }
        }
        F _ → {}
    }
    ^ ( database_get db key )
}

@ transaction_commit Transaction tx → !v NurlDbErr {
    : *TransactionState txs ( txn_runtime_state tx )
    : !v NurlDbErr active_r ( txn_runtime_require_active txs )
    ?? active_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : *EnvState env # *EnvState . txs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : ( Vec i ) page_write_gates ( vec_new [i] )
    : ~ !v NurlDbErr gate_r @ !v NurlDbErr { T 0 }
    ? ( engine_is_page_v2 . . env config engine ) {
        = gate_r ( page_engine_writer_gates_enter . env page_catalog . txs writes page_write_gates )
    } {}
    ?? gate_r {
        F e → {
            ( vec_free [i] page_write_gates )
            ^ @ !v NurlDbErr { F e }
        }
        T _ → {}
    }
    : ( Vec u ) empty ( format_payload_empty )
    : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_commit ) . txs id 0 empty )
    ( vec_free [u] empty )
    ?? append_r {
        F e → {
            ?? e {
                DbDurabilityAmbiguous → {
                    : !v NurlDbErr apply_r ( __apply_writes env . txs writes )
                    ? ( engine_is_page_v2 . . env config engine ) {
                        ( page_engine_writer_gates_exit . env page_catalog page_write_gates )
                    } {}
                    ( vec_free [i] page_write_gates )
                    ?? apply_r {
                        F _ → {
                            ( __txn_close_after_commit_apply_failure env txs )
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                        }
                        T _ → {
                            ( txn_runtime_close_after_sync_ambiguity . env locks txs )
                            ^ @ !v NurlDbErr { F e }
                        }
                    }
                }
                _ → {
                    ? ( engine_is_page_v2 . . env config engine ) {
                        ( page_engine_writer_gates_exit . env page_catalog page_write_gates )
                    } {}
                    ( vec_free [i] page_write_gates )
                    ( txn_runtime_close_after_append_failure . env locks txs )
                    ^ @ !v NurlDbErr { F e }
                }
            }
        }
        T _ → {
            : !v NurlDbErr apply_r ( __apply_writes env . txs writes )
            ? ( engine_is_page_v2 . . env config engine ) {
                ( page_engine_writer_gates_exit . env page_catalog page_write_gates )
            } {}
            ( vec_free [i] page_write_gates )
            ?? apply_r {
                F _ → {
                    ( __txn_close_after_commit_apply_failure env txs )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                }
                T _ → {
                    ( txn_runtime_close_success . env locks txs )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ transaction_abort Transaction tx → !v NurlDbErr {
    : *TransactionState txs ( txn_runtime_state tx )
    : !v NurlDbErr active_r ( txn_runtime_require_active txs )
    ?? active_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : *EnvState env # *EnvState . txs env
    : ( Vec u ) empty ( format_payload_empty )
    : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_abort ) . txs id 0 empty )
    ( vec_free [u] empty )
    ( txn_runtime_close_abort . env locks txs )
    ?? append_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → ^ @ !v NurlDbErr { T 0 }
    }
}

@ transaction_free Transaction tx → v {
    : *TransactionState txs ( txn_runtime_state tx )
    : *EnvState env # *EnvState . txs env
    ( txn_runtime_release_active_locks . env locks txs )
    ? > . env open_transactions 0 {
        = . env open_transactions - . env open_transactions 1
    } {}
    ( txn_writes_clear . txs writes )
    ( nurl_free . tx ctl )
}

@ database_put Database db ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : !Transaction NurlDbErr begin_r ( transaction_begin @ Environment { . dbs env } )
    ?? begin_r {
        F e → ^ @ !v NurlDbErr { F e }
        T tx → {
            : !v NurlDbErr put_r ( transaction_put tx db key value )
            ?? put_r {
                F e → {
                    : !v NurlDbErr ar ( transaction_abort tx )
                    ?? ar { T _ → {} F _ → {} }
                    ( transaction_free tx )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {
                    : !v NurlDbErr cr ( transaction_commit tx )
                    ( transaction_free tx )
                    ^ cr
                }
            }
        }
    }
}

@ database_get Database db ( Vec u ) key → ?( Vec u ) {
    : !DbValue NurlDbErr checked ( database_get_checked db key )
    ?? checked {
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
        T value → {
            ? . value found {
                ^ @ ?( Vec u ) { T . value value }
            } {
                ^ @ ?( Vec u ) { F . value value }
            }
        }
    }
}

@ database_get_checked Database db ( Vec u ) key → !DbValue NurlDbErr {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !DbValue NurlDbErr { F e } T _ → {} }
    ? ( engine_is_page_v2 . . env config engine ) {
        ^ ( page_engine_get_checked . env page_catalog . dbs id key )
    } {}
    : ?( Vec u ) got ( legacy_get . env stores . dbs id key )
    ?? got {
        T value → ^ @ !DbValue NurlDbErr { T @ DbValue { T value } }
        F empty → ^ @ !DbValue NurlDbErr { T @ DbValue { F empty } }
    }
}

@ database_delete Database db ( Vec u ) key → !b NurlDbErr {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : !Transaction NurlDbErr begin_r ( transaction_begin @ Environment { . dbs env } )
    ?? begin_r {
        F e → ^ @ !b NurlDbErr { F e }
        T tx → {
            : ?( Vec u ) before ( database_get db key )
            : ~ b existed F
            ?? before { T value → { = existed T ( vec_free [u] value ) } F empty → ( vec_free [u] empty ) }
            : !v NurlDbErr del_r ( transaction_delete tx db key )
            ?? del_r {
                F e → {
                    : !v NurlDbErr ar ( transaction_abort tx )
                    ?? ar { T _ → {} F _ → {} }
                    ( transaction_free tx )
                    ^ @ !b NurlDbErr { F e }
                }
                T _ → {
                    : !v NurlDbErr cr ( transaction_commit tx )
                    ( transaction_free tx )
                    ?? cr {
                        F e → ^ @ !b NurlDbErr { F e }
                        T _ → ^ @ !b NurlDbErr { T existed }
                    }
                }
            }
        }
    }
}

@ database_count Database db → i {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    ? ( engine_is_page_v2 . . env config engine ) {
        ^ ( page_engine_count . env page_catalog . dbs id )
    } {}
    ^ ( legacy_count . env stores . dbs id )
}

@ env_database_count Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_engine_database_count . st page_catalog )
    } {}
    ^ ( vec_len [LegacyDbEntry] . st catalog )
}

@ env_next_lsn Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ^ ( log_next_lsn . st log )
}
