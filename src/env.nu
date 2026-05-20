// nurl-db/src/env.nu — environment and named database catalog.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/engine.nu`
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
$ `nurl-db/src/recovery.nu`
$ `nurl-db/src/cleaner.nu`

: DbEntry {
    i id
    String name
}

: DbStore {
    i id
    Tree tree
}

: ReplayTxn {
    i txn_id
    ( Vec TxnWrite ) writes
}

: EnvState {
    EnvConfig config
    LogManager log
    ( Vec DbEntry ) catalog
    ( Vec DbStore ) stores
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

: EnvOwnerLock {
    String path
    b held
}

: ~ s __env_open_registry ``
: ~ i __env_open_registry_count 0
: ~ i __env_open_registry_cap 0

: DatabaseState {
    s env
    i id
    String name
}

: Database { s ctl }

@ __db_entry_free DbEntry e → v {
    ( string_free . e name )
}

@ __db_store_free DbStore s → v {
    ( tree_free . s tree )
}

@ __replay_txn_free ReplayTxn tx → v {
    ( txn_writes_clear . tx writes )
}

@ __env_home_copy s home → s {
    : i n ( nurl_str_len home )
    : s copy ( nurl_alloc + n 1 )
    ? == # i copy 0 { ^ copy } {}
    : *u src # *u home
    : *u dst # *u copy
    ? > n 0 { ( nurl_memcpy dst src n ) } {}
    : u zero # u 0
    = . dst n zero
    ^ copy
}

@ __env_registry_ensure_cap → b {
    ? == __env_open_registry_cap 0 {
        = __env_open_registry_cap 8
        = __env_open_registry ( nurl_zalloc * __env_open_registry_cap 8 )
        ^ != # i __env_open_registry 0
    } {}
    ? < __env_open_registry_count __env_open_registry_cap {
        ^ T
    } {}
    : i new_cap * __env_open_registry_cap 2
    : s grown ( nurl_realloc __env_open_registry * new_cap 8 )
    ? == # i grown 0 { ^ F } {}
    = __env_open_registry grown
    = __env_open_registry_cap new_cap
    ^ T
}

@ __env_registry_find s home → i {
    : ~ i k 0
    ~ < k __env_open_registry_count {
        : i raw ( nurl_peek __env_open_registry * k 8 )
        ? != raw 0 {
            ? == ( nurl_str_eq # s raw home ) 1 { ^ k } {}
        } {}
        = k + k 1
    }
    ^ -1
}

@ __env_registry_register s home → !v NurlDbErr {
    ? >= ( __env_registry_find home ) 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbEnvOpen } }
    } {}
    ? ! ( __env_registry_ensure_cap ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    : s copy ( __env_home_copy home )
    ? == # i copy 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    ( nurl_poke __env_open_registry * __env_open_registry_count 8 # i copy )
    = __env_open_registry_count + __env_open_registry_count 1
    ^ @ !v NurlDbErr { T 0 }
}

@ __env_registry_unregister s home → v {
    : i idx ( __env_registry_find home )
    ? >= idx 0 {
        : i raw ( nurl_peek __env_open_registry * idx 8 )
        ? != raw 0 { ( nurl_free # s raw ) } {}
        : i last_idx - __env_open_registry_count 1
        ? != idx last_idx {
            : i last_raw ( nurl_peek __env_open_registry * last_idx 8 )
            ( nurl_poke __env_open_registry * idx 8 last_raw )
        } {}
        ( nurl_poke __env_open_registry * last_idx 8 0 )
        = __env_open_registry_count last_idx
    } {}
}

@ env_home_is_open s home → b {
    ^ >= ( __env_registry_find home ) 0
}

@ env_owner_lock_none → EnvOwnerLock {
    ^ @ EnvOwnerLock { ( string_new ) F }
}

@ env_owner_lock_path s home → String {
    ^ ( path_join home `owner.lock` )
}

@ __env_lock_ensure_home s home → !v NurlDbErr {
    ? ( file_exists home ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    : !v IoErr created ( dir_create home )
    ?? created {
        T _ → {
            : !v IoErr _ ( dir_sync home )
            ^ @ !v NurlDbErr { T 0 }
        }
        F e → {
            ?? e {
                AlreadyExists → ^ @ !v NurlDbErr { T 0 }
                _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
            }
        }
    }
}

@ env_owner_lock_acquire s home → !EnvOwnerLock NurlDbErr {
    : !v NurlDbErr home_r ( __env_lock_ensure_home home )
    ?? home_r {
        F e → ^ @ !EnvOwnerLock NurlDbErr { F e }
        T _ → {
            : String lock_path ( env_owner_lock_path home )
            : !v IoErr made ( dir_create ( string_data lock_path ) )
            ?? made {
                T _ → {
                    : !v IoErr _ ( dir_sync home )
                    ^ @ !EnvOwnerLock NurlDbErr { T @ EnvOwnerLock { lock_path T } }
                }
                F e → {
                    ( string_free lock_path )
                    ?? e {
                        AlreadyExists → ^ @ !EnvOwnerLock NurlDbErr { F @ NurlDbErr { DbEnvOpen } }
                        _ → ^ @ !EnvOwnerLock NurlDbErr { F @ NurlDbErr { DbIo } }
                    }
                }
            }
        }
    }
}

@ env_owner_lock_release EnvOwnerLock lock → v {
    ? . lock held {
        ? ( file_exists ( string_data . lock path ) ) {
            : !v IoErr _ ( dir_remove ( string_data . lock path ) )
        } {}
    } {}
    ( string_free . lock path )
}

@ manifest_file_path s home → String {
    ^ ( path_join home `MANIFEST` )
}

@ manifest_payload_state EnvConfig cfg s state → String {
    : String out ( string_with_cap 192 )
    ( string_push_str out `NURLDB-MANIFEST-1\n` )
    ( string_push_str out `engine=` )
    ( string_push_str out ( storage_engine_name . cfg engine ) )
    ( string_push_str out `\n` )
    ( string_push_str out `durability=` )
    ( string_push_str out ( durability_name . cfg durability ) )
    ( string_push_str out `\n` )
    ( string_push_str out `page-size=` )
    ( string_push_int out ( page_engine_default_page_size ) )
    ( string_push_str out `\n` )
    ( string_push_str out `page-file=pages-v2.ndp\n` )
    ( string_push_str out `log-magic=NDB1\n` )
    ( string_push_str out `state=` )
    ( string_push_str out state )
    ( string_push_str out `\n` )
    ^ out
}

@ manifest_identity_matches String got EnvConfig cfg → b {
    : ( Vec String ) lines ( string_split got `\n` )
    : i line_count ( vec_len [String] lines )
    : ~ b count_ok == line_count 7
    ? == line_count 8 {
        ? ( __manifest_line_matches_raw lines 7 `` ) {
            = count_ok T
        } {}
    } {}
    ? ! count_ok {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 0 `NURLDB-MANIFEST-1` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    : String engine_line ( string_new )
    ( string_push_str engine_line `engine=` )
    ( string_push_str engine_line ( storage_engine_name . cfg engine ) )
    : b engine_ok ( __manifest_line_matches_string lines 1 engine_line )
    ( string_free engine_line )
    ? ! engine_ok {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    : String durability_line ( string_new )
    ( string_push_str durability_line `durability=` )
    ( string_push_str durability_line ( durability_name . cfg durability ) )
    : b durability_ok ( __manifest_line_matches_string lines 2 durability_line )
    ( string_free durability_line )
    ? ! durability_ok {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 3 `page-size=4096` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 4 `page-file=pages-v2.ndp` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 5 `log-magic=NDB1` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_state_line_ok lines 6 ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
    ^ T
}

@ __manifest_line_matches_raw ( Vec String ) lines i idx s expected → b {
    : ?String line_opt ( vec_get [String] lines idx )
    ?? line_opt {
        T line → ^ == ( nurl_str_eq ( string_data line ) expected ) 1
        F _ → {}
    }
    ^ F
}

@ __manifest_line_matches_string ( Vec String ) lines i idx String expected → b {
    : ?String line_opt ( vec_get [String] lines idx )
    ?? line_opt {
        T line → ^ ( string_eq line expected )
        F _ → {}
    }
    ^ F
}

@ __manifest_state_line_ok ( Vec String ) lines i idx → b {
    ^ | ( __manifest_line_matches_raw lines idx `state=clean` ) ( __manifest_line_matches_raw lines idx `state=dirty` )
}

@ manifest_page_v2_sync_identity_matches String got → b {
    : EnvConfig cfg ( env_config_default `` )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : b ok ( manifest_identity_matches got cfg )
    ( env_config_free cfg )
    ^ ok
}

@ manifest_write_state EnvConfig cfg s state → !v NurlDbErr {
    ? ( fault_should_fail ( fault_manifest_write ) ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    : String path ( manifest_file_path ( string_data . cfg home ) )
    : String payload ( manifest_payload_state cfg state )
    : !v IoErr wr ( write_file ( string_data path ) ( string_data payload ) )
    ?? wr {
        F _ → {
            ( string_free path )
            ( string_free payload )
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
        }
        T _ → {
            : !v IoErr _ ( dir_sync ( string_data . cfg home ) )
            ( string_free path )
            ( string_free payload )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ manifest_validate_production_profile EnvConfig cfg → !v NurlDbErr {
    ? ! ( engine_is_page_v2 . cfg engine ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ?? . cfg durability {
        Sync → ^ @ !v NurlDbErr { T 0 }
        _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    }
}

@ manifest_validate_or_create EnvConfig cfg → !v NurlDbErr {
    : !v NurlDbErr profile_r ( manifest_validate_production_profile cfg )
    ?? profile_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : String path ( manifest_file_path ( string_data . cfg home ) )
            ? ( file_exists ( string_data path ) ) {
                : !String IoErr read_r ( read_file ( string_data path ) )
                ?? read_r {
                    F _ → {
                        ( string_free path )
                        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
                    }
                    T got → {
                        : b same ( manifest_identity_matches got cfg )
                        ( string_free got )
                        ( string_free path )
                        ? same {
                            ^ ( manifest_write_state cfg `dirty` )
                        } {
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbManifestMismatch } }
                        }
                    }
                }
            } {
                ( string_free path )
                ^ ( manifest_write_state cfg `dirty` )
            }
        }
    }
}

@ __catalog_find ( Vec DbEntry ) catalog s name → ?DbEntry {
    : i n ( vec_len [DbEntry] catalog )
    : ~ i k 0
    ~ < k n {
        : ?DbEntry got ( vec_get [DbEntry] catalog k )
        ?? got {
            T e → {
                ? == ( nurl_str_eq ( string_data . e name ) name ) 1 {
                    ^ @ ?DbEntry { T e }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?DbEntry { F @ DbEntry { 0 ( string_new ) } }
}

@ __catalog_add ( Vec DbEntry ) catalog i id s name → v {
    : ?DbEntry existing ( __catalog_find catalog name )
    ?? existing {
        T e → {}
        F empty → {
            ( string_free . empty name )
            ( vec_push [DbEntry] catalog @ DbEntry { id ( string_from name ) } )
        }
    }
}

@ __store_find ( Vec DbStore ) stores i id → ?Tree {
    : i n ( vec_len [DbStore] stores )
    : ~ i k 0
    ~ < k n {
        : ?DbStore got ( vec_get [DbStore] stores k )
        ?? got {
            T s → {
                ? == . s id id { ^ @ ?Tree { T . s tree } } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?Tree { F @ Tree { `` } }
}

@ __store_ensure ( Vec DbStore ) stores i id → Tree {
    : ?Tree existing ( __store_find stores id )
    ?? existing {
        T tree → ^ tree
        F empty → {
            : Tree tree ( tree_new )
            ( vec_push [DbStore] stores @ DbStore { id tree } )
            ^ tree
        }
    }
}

@ __apply_put *EnvState st i db_id ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_catalog_put . st page_catalog db_id key value )
    } {}
    : ?Tree tree_opt ( __store_find . st stores db_id )
    ?? tree_opt {
        T tree → {
            ( tree_put tree key value )
            ^ @ !v NurlDbErr { T 0 }
        }
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

@ __apply_delete *EnvState st i db_id ( Vec u ) key → !b NurlDbErr {
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_catalog_delete . st page_catalog db_id key )
    } {}
    : ?Tree tree_opt ( __store_find . st stores db_id )
    ?? tree_opt {
        T tree → ^ @ !b NurlDbErr { T ( tree_delete tree key ) }
        F _ → ^ @ !b NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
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

@ __page_v2_visible_exists *EnvState st i db_id ( Vec u ) key → b {
    : ?( Vec u ) got ( page_catalog_get . st page_catalog db_id key )
    ?? got {
        T value → {
            ( vec_free [u] value )
            ^ T
        }
        F empty → {
            ( vec_free [u] empty )
            ^ F
        }
    }
}

@ __page_v2_projected_count_after_put *EnvState st i db_id ( Vec TxnWrite ) writes ( Vec u ) key → i {
    : ~ i projected ( page_catalog_count . st page_catalog db_id )
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? & == . w db_id db_id ! ( bytes_eq . w key key ) {
                    : b base_exists ( __page_v2_visible_exists st db_id . w key )
                    ? == . w kind ( txn_write_put_kind ) {
                        ? ! base_exists { = projected + projected 1 } {}
                    } {}
                    ? == . w kind ( txn_write_delete_kind ) {
                        ? base_exists { = projected - projected 1 } {}
                    } {}
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ? ! ( __page_v2_visible_exists st db_id key ) {
        = projected + projected 1
    } {}
    ^ projected
}

@ __page_v2_production_key_bounds *EnvState st ( Vec u ) key → !v NurlDbErr {
    ? ! & . . st config production ( engine_is_page_v2 . . st config engine ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    ? > ( vec_len [u] key ) ( page_v2_limited_production_max_key_bytes ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_v2_production_put_bounds *EnvState st i db_id ( Vec TxnWrite ) writes ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : !v NurlDbErr key_r ( __page_v2_production_key_bounds st key )
    ?? key_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    ? ! & . . st config production ( engine_is_page_v2 . . st config engine ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    ? > ( vec_len [u] value ) ( page_v2_limited_production_max_value_bytes ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    : i projected ( __page_v2_projected_count_after_put st db_id writes key )
    ? > projected ( page_v2_limited_production_max_records ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __txn_close_after_commit_apply_failure *EnvState env *TransactionState txs → v {
    = . env recovery_required T
    ( lock_release_txn . env locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ __int_vec_contains ( Vec i ) values i needle → b {
    : i n ( vec_len [i] values )
    : ~ i k 0
    ~ < k n {
        : ?i got ( vec_get [i] values k )
        ?? got {
            T value → ? == value needle { ^ T } {}
            F _ → {}
        }
        = k + k 1
    }
    ^ F
}

@ __page_writer_gates_exit *EnvState st ( Vec i ) db_ids → v {
    : i n ( vec_len [i] db_ids )
    : ~ i k 0
    ~ < k n {
        : ?i got ( vec_get [i] db_ids k )
        ?? got {
            T db_id → {
                : ?PageBtree tree_opt ( page_catalog_tree . st page_catalog db_id )
                ?? tree_opt {
                    T tree → ( page_cache_writer_exit ( page_btree_cache tree ) )
                    F _ → {}
                }
            }
            F _ → {}
        }
        = k + k 1
    }
}

@ __page_writer_gates_enter *EnvState st ( Vec TxnWrite ) writes ( Vec i ) acquired_db_ids → !v NurlDbErr {
    ? ! ( engine_is_page_v2 . . st config engine ) { ^ @ !v NurlDbErr { T 0 } } {}
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? ! ( __int_vec_contains acquired_db_ids . w db_id ) {
                    : ?PageBtree tree_opt ( page_catalog_tree . st page_catalog . w db_id )
                    ?? tree_opt {
                        T tree → {
                            : !v NurlDbErr gate_r ( page_cache_writer_enter ( page_btree_cache tree ) )
                            ?? gate_r {
                                T _ → ( vec_push [i] acquired_db_ids . w db_id )
                                F e → {
                                    ( __page_writer_gates_exit st acquired_db_ids )
                                    ^ @ !v NurlDbErr { F e }
                                }
                            }
                        }
                        F _ → {
                            ( __page_writer_gates_exit st acquired_db_ids )
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                    }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ __checkpoint_payload *EnvState st → !( Vec u ) NurlDbErr {
    : i db_count ( vec_len [DbEntry] . st catalog )
    : ( Vec u ) out ( vec_with_cap [u] 128 )
    ( bytes_push_u64_be out # u64 . st next_db_id )
    ( bytes_push_u64_be out # u64 . st next_txn_id )
    ( bytes_push_u32_be out # u32 db_count )
    : ~ i k 0
    ~ < k db_count {
        : ?DbEntry db_opt ( vec_get [DbEntry] . st catalog k )
        ?? db_opt {
            T db → {
                : ( Vec u ) name_bytes ( bytes_from_str ( string_data . db name ) )
                : ?Tree tree_opt ( __store_find . st stores . db id )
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
        ( __catalog_add . st catalog db_id ( string_data name ) )
        : Tree tree ( __store_ensure . st stores db_id )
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
                                ( __catalog_add . st catalog db_id ( string_data db_name ) )
                                : Tree _ ( __store_ensure . st stores db_id )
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
                    = . st catalog ( vec_new [DbEntry] )
                    = . st stores ( vec_new [DbStore] )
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
                        : !PageCatalog NurlDbErr catalog_r ( page_catalog_new ( page_engine_default_page_size ) )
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
                        ( vec_free_with [DbEntry] . st catalog \ DbEntry e → v { ( __db_entry_free e ) } )
                        ( vec_free_with [DbStore] . st stores \ DbStore s → v { ( __db_store_free s ) } )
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
                        = . st next_db_id ( page_catalog_next_db_id . st page_catalog )
                        = . st next_txn_id ( page_catalog_next_txn_id . st page_catalog )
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
                            ( vec_free_with [DbEntry] . st catalog \ DbEntry e → v { ( __db_entry_free e ) } )
                            ( vec_free_with [DbStore] . st stores \ DbStore s → v { ( __db_store_free s ) } )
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
    : !v NurlDbErr close_r ( log_close . st log )
    ?? close_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : ~ b clean_ok T
            : ~ NurlDbErr clean_err @ NurlDbErr { DbIo }
            ? . st recovery_required {
                = clean_ok F
                = clean_err @ NurlDbErr { DbRecoveryRequired }
            } {}
            ? & . . st config production ! . st recovery_required {
                : !v NurlDbErr clean_r ( manifest_write_state . st config `clean` )
                ?? clean_r {
                    T _ → {}
                    F _ → {}
                }
            } {}
            ( env_owner_lock_release . st owner_lock )
            ( __env_registry_unregister ( string_data . . st config home ) )
            ( env_config_free . st config )
            ( vec_free_with [DbEntry] . st catalog \ DbEntry e → v { ( __db_entry_free e ) } )
            ( vec_free_with [DbStore] . st stores \ DbStore s → v { ( __db_store_free s ) } )
            ( page_catalog_free . st page_catalog )
            ( lock_table_free . st locks )
            ( nurl_free . env ctl )
            ? ! clean_ok {
                ^ @ !v NurlDbErr { F clean_err }
            } {}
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
        ( page_catalog_set_next_txn_id . st page_catalog . st next_txn_id )
        ^ ( page_catalog_checkpoint_home . st page_catalog . st log ( string_data . . st config home ) )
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
                ^ ( page_cleaner_clean_home ( string_data . . st config home ) . st page_catalog checkpoint_lsn )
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
        : ?i existing_id ( page_catalog_database_id . st page_catalog name )
        ?? existing_id {
            T id → ^ @ !Database NurlDbErr { T ( __database_new . env ctl id name ) }
            F _ → {}
        }
        : i id ( page_catalog_next_db_id . st page_catalog )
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
                : !v NurlDbErr ensure_r ( page_catalog_ensure_db . st page_catalog id name )
                ?? ensure_r {
                    F e → ^ @ !Database NurlDbErr { F e }
                    T _ → {
                        = . st next_db_id ( page_catalog_next_db_id . st page_catalog )
                        ^ @ !Database NurlDbErr { T ( __database_new . env ctl id name ) }
                    }
                }
            }
        }
    } {}
    : ?DbEntry found ( __catalog_find . st catalog name )
    ?? found {
        T e → ^ @ !Database NurlDbErr { T ( __database_new . env ctl . e id ( string_data . e name ) ) }
        F empty → {
            ( string_free . empty name )
            : i id . st next_db_id
            : ( Vec u ) payload ( format_payload_db_create id name )
            : !i NurlDbErr append_r ( log_append_record . st log ( ndb_record_db_create ) 0 id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → ^ @ !Database NurlDbErr { F e }
                T _ → {
                    ( __catalog_add . st catalog id name )
                    : Tree _ ( __store_ensure . st stores id )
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
    ^ ( __store_find . env stores . dbs id )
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

@ __txn_state Transaction tx → *TransactionState {
    ^ # *TransactionState . tx ctl
}

@ __txn_close_after_storage_failure *EnvState env *TransactionState txs → v {
    ( lock_release_txn . env locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
}

@ transaction_put Transaction tx Database db ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : *TransactionState txs ( __txn_state tx )
    ? ! . txs active { ^ @ !v NurlDbErr { F @ NurlDbErr { DbTxnClosed } } } {}
    : *DatabaseState dbs # *DatabaseState . db ctl
    ? != . txs env . dbs env { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : *EnvState env # *EnvState . txs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr bounds_r ( __page_v2_production_put_bounds env . dbs id . txs writes key value )
    ?? bounds_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr lock_r ( lock_acquire . env locks . txs id . dbs id key )
    ?? lock_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : ( Vec u ) payload ( format_payload_put key value )
            : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_put ) . txs id . dbs id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → {
                    ( __txn_close_after_storage_failure env txs )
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
    : *TransactionState txs ( __txn_state tx )
    ? ! . txs active { ^ @ !v NurlDbErr { F @ NurlDbErr { DbTxnClosed } } } {}
    : *DatabaseState dbs # *DatabaseState . db ctl
    ? != . txs env . dbs env { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : *EnvState env # *EnvState . txs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr bounds_r ( __page_v2_production_key_bounds env key )
    ?? bounds_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : !v NurlDbErr lock_r ( lock_acquire . env locks . txs id . dbs id key )
    ?? lock_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : ( Vec u ) payload ( format_payload_delete key )
            : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_delete ) . txs id . dbs id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → {
                    ( __txn_close_after_storage_failure env txs )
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
    : *TransactionState txs ( __txn_state tx )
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
    : *TransactionState txs ( __txn_state tx )
    ? ! . txs active { ^ @ !v NurlDbErr { F @ NurlDbErr { DbTxnClosed } } } {}
    : *EnvState env # *EnvState . txs env
    : !v NurlDbErr rr ( __env_recovery_required env )
    ?? rr { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : ( Vec i ) page_write_gates ( vec_new [i] )
    : !v NurlDbErr gate_r ( __page_writer_gates_enter env . txs writes page_write_gates )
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
                    ( __page_writer_gates_exit env page_write_gates )
                    ( vec_free [i] page_write_gates )
                    ?? apply_r {
                        F _ → {
                            ( __txn_close_after_commit_apply_failure env txs )
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                        }
                        T _ → {
                            ( lock_release_txn . env locks . txs id )
                            ( txn_writes_reset . txs writes )
                            = . txs active F
                            ^ @ !v NurlDbErr { F e }
                        }
                    }
                }
                _ → {
                    ( __page_writer_gates_exit env page_write_gates )
                    ( vec_free [i] page_write_gates )
                    ( __txn_close_after_storage_failure env txs )
                    ^ @ !v NurlDbErr { F e }
                }
            }
        }
        T _ → {
            : !v NurlDbErr apply_r ( __apply_writes env . txs writes )
            ( __page_writer_gates_exit env page_write_gates )
            ( vec_free [i] page_write_gates )
            ?? apply_r {
                F _ → {
                    ( __txn_close_after_commit_apply_failure env txs )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                }
                T _ → {
                    ( lock_release_txn . env locks . txs id )
                    ( txn_writes_reset . txs writes )
                    = . txs active F
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ transaction_abort Transaction tx → !v NurlDbErr {
    : *TransactionState txs ( __txn_state tx )
    ? ! . txs active { ^ @ !v NurlDbErr { F @ NurlDbErr { DbTxnClosed } } } {}
    : *EnvState env # *EnvState . txs env
    : ( Vec u ) empty ( format_payload_empty )
    : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_abort ) . txs id 0 empty )
    ( vec_free [u] empty )
    ( lock_release_txn . env locks . txs id )
    ( txn_writes_reset . txs writes )
    = . txs active F
    ?? append_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → ^ @ !v NurlDbErr { T 0 }
    }
}

@ transaction_free Transaction tx → v {
    : *TransactionState txs ( __txn_state tx )
    : *EnvState env # *EnvState . txs env
    ? . txs active {
        ( lock_release_txn . env locks . txs id )
    } {}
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
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    ? ( engine_is_page_v2 . . env config engine ) {
        ^ ( page_catalog_get . env page_catalog . dbs id key )
    } {}
    : ?Tree tree_opt ( __database_tree db )
    ?? tree_opt {
        T tree → ^ ( tree_get tree key )
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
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
        ^ ( page_catalog_count . env page_catalog . dbs id )
    } {}
    : ?Tree tree_opt ( __database_tree db )
    ?? tree_opt {
        T tree → ^ ( tree_len tree )
        F _ → {}
    }
    ^ 0
}

@ env_database_count Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ? ( engine_is_page_v2 . . st config engine ) {
        ^ ( page_catalog_db_count . st page_catalog )
    } {}
    ^ ( vec_len [DbEntry] . st catalog )
}

@ env_next_lsn Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ^ ( log_next_lsn . st log )
}
