// nurl-db/src/salvage.nu — read-only best-effort key/value export.

$ `stdlib/core/vec.nu`
$ `stdlib/core/string.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/txn.nu`
$ `nurl-db/src/page_engine.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_catalog_verify.nu`
$ `nurl-db/src/page_inspect.nu`

pub : SalvageReplayTxn {
    i txn_id
    ( Vec TxnWrite ) writes
}

@ __salvage_txn_free SalvageReplayTxn tx → v {
    ( txn_writes_clear . tx writes )
}

@ __salvage_find ( Vec SalvageReplayTxn ) txns i txn_id → ?i {
    : ~ i k 0
    ~ < k ( vec_len [SalvageReplayTxn] txns ) {
        : ?SalvageReplayTxn got ( vec_get [SalvageReplayTxn] txns k )
        ?? got {
            T tx → { ? == . tx txn_id txn_id { ^ @ ?i { T k } } {} }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?i { F 0 }
}

@ __salvage_ensure ( Vec SalvageReplayTxn ) txns i txn_id → ( Vec TxnWrite ) {
    : ?i idx_opt ( __salvage_find txns txn_id )
    ?? idx_opt {
        T idx → {
            : ?SalvageReplayTxn got ( vec_get [SalvageReplayTxn] txns idx )
            ?? got { T tx → ^ . tx writes F _ → {} }
        }
        F _ → {}
    }
    : ( Vec TxnWrite ) writes ( vec_new [TxnWrite] )
    ( vec_push [SalvageReplayTxn] txns @ SalvageReplayTxn { txn_id writes } )
    ^ writes
}

@ __salvage_remove ( Vec SalvageReplayTxn ) txns i txn_id → ?SalvageReplayTxn {
    : ?i idx_opt ( __salvage_find txns txn_id )
    ?? idx_opt {
        T idx → ^ ( vec_remove [SalvageReplayTxn] txns idx )
        F _ → {}
    }
    ^ @ ?SalvageReplayTxn { F @ SalvageReplayTxn { 0 ( vec_new [TxnWrite] ) } }
}

@ __salvage_apply_writes PageCatalog catalog ( Vec TxnWrite ) writes → !v NurlDbErr {
    : ~ i k 0
    ~ < k ( vec_len [TxnWrite] writes ) {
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

@ __salvage_log_only_catalog LogScanResult scan → !PageCatalog NurlDbErr {
    : !PageCatalog NurlDbErr cat_r ( page_catalog_new ( page_engine_default_page_size ) )
    ?? cat_r {
        F e → ^ @ !PageCatalog NurlDbErr { F e }
        T catalog → {
            : ( Vec SalvageReplayTxn ) pending ( vec_new [SalvageReplayTxn] )
            : ~ i k 0
            ~ < k ( vec_len [NdbRecord] . scan records ) {
                : ?NdbRecord rec_opt ( vec_get [NdbRecord] . scan records k )
                ?? rec_opt {
                    T rec → {
                        ? == . rec kind ( ndb_record_db_create ) {
                            : ?i id_opt ( format_payload_db_create_id . rec payload )
                            : ?String name_opt ( format_payload_db_create_name . rec payload )
                            : ~ i db_id 0
                            : ~ String db_name ( string_new )
                            : ~ b ok_id F
                            : ~ b ok_name F
                            ?? id_opt { T id → { = db_id id = ok_id T } F _ → {} }
                            ?? name_opt {
                                T name → { ( string_free db_name ) = db_name name = ok_name T }
                                F empty → ( string_free empty )
                            }
                            ? & ok_id ok_name {
                                : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog db_id ( string_data db_name ) )
                                ( string_free db_name )
                                ?? ensure_r {
                                    F e → {
                                        ( vec_free_with [SalvageReplayTxn] pending \ SalvageReplayTxn tx → v { ( __salvage_txn_free tx ) } )
                                        ( page_catalog_free catalog )
                                        ^ @ !PageCatalog NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                            } {
                                ( string_free db_name )
                            }
                        } {}
                        ? & == . rec kind ( ndb_record_txn_begin ) > . rec txn_id 0 {
                            : ( Vec TxnWrite ) _ ( __salvage_ensure pending . rec txn_id )
                        } {}
                        ? == . rec kind ( ndb_record_put ) {
                            : ?( Vec u ) key_opt ( format_payload_put_key . rec payload )
                            : ?( Vec u ) value_opt ( format_payload_put_value . rec payload )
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
                                                        ( vec_free_with [SalvageReplayTxn] pending \ SalvageReplayTxn tx → v { ( __salvage_txn_free tx ) } )
                                                        ( page_catalog_free catalog )
                                                        ^ @ !PageCatalog NurlDbErr { F e }
                                                    }
                                                    T _ → {}
                                                }
                                            } {
                                                : ( Vec TxnWrite ) writes ( __salvage_ensure pending . rec txn_id )
                                                ( txn_write_upsert_put writes . rec db_id key value )
                                            }
                                            ( vec_free [u] value )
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
                                                ( vec_free_with [SalvageReplayTxn] pending \ SalvageReplayTxn tx → v { ( __salvage_txn_free tx ) } )
                                                ( page_catalog_free catalog )
                                                ^ @ !PageCatalog NurlDbErr { F e }
                                            }
                                            T _ → {}
                                        }
                                    } {
                                        : ( Vec TxnWrite ) writes ( __salvage_ensure pending . rec txn_id )
                                        ( txn_write_upsert_delete writes . rec db_id key )
                                    }
                                    ( vec_free [u] key )
                                }
                                F empty_k → ( vec_free [u] empty_k )
                            }
                        } {}
                        ? & == . rec kind ( ndb_record_commit ) > . rec txn_id 0 {
                            : ?SalvageReplayTxn tx_opt ( __salvage_remove pending . rec txn_id )
                            ?? tx_opt {
                                T tx → {
                                    : !v NurlDbErr apply_r ( __salvage_apply_writes catalog . tx writes )
                                    ( __salvage_txn_free tx )
                                    ?? apply_r {
                                        F e → {
                                            ( vec_free_with [SalvageReplayTxn] pending \ SalvageReplayTxn rt → v { ( __salvage_txn_free rt ) } )
                                            ( page_catalog_free catalog )
                                            ^ @ !PageCatalog NurlDbErr { F e }
                                        }
                                        T _ → {}
                                    }
                                }
                                F empty → ( __salvage_txn_free empty )
                            }
                        } {}
                        ? & == . rec kind ( ndb_record_abort ) > . rec txn_id 0 {
                            : ?SalvageReplayTxn tx_opt ( __salvage_remove pending . rec txn_id )
                            ?? tx_opt {
                                T tx → ( __salvage_txn_free tx )
                                F empty → ( __salvage_txn_free empty )
                            }
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free_with [SalvageReplayTxn] pending \ SalvageReplayTxn tx → v { ( __salvage_txn_free tx ) } )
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

pub @ salvage_entries_free ( Vec PageCatalogKv ) entries → v {
    ( page_catalog_entries_free entries )
}

pub @ salvage_home s home → !( Vec PageCatalogKv ) NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !( Vec PageCatalogKv ) NurlDbErr { F e }
        T scan → {
            : !PageCatalog NurlDbErr recovered_r ( page_inspect_recover_scan_with_home scan ( page_engine_default_page_size ) home T )
            : ~ PageCatalog catalog @ PageCatalog { `0` }
            : ~ b have_catalog F
            ?? recovered_r {
                T recovered → { = catalog recovered = have_catalog T }
                F _ → {
                    : !PageCatalog NurlDbErr log_only_r ( __salvage_log_only_catalog scan )
                    ?? log_only_r {
                        T log_only → { = catalog log_only = have_catalog T }
                        F e → {
                            ( log_scan_result_free scan )
                            ^ @ !( Vec PageCatalogKv ) NurlDbErr { F e }
                        }
                    }
                }
            }
            : !( Vec PageCatalogKv ) NurlDbErr entries_r ( page_catalog_entries_snapshot catalog )
            ( page_catalog_free catalog )
            ( log_scan_result_free scan )
            ^ entries_r
        }
    }
}
