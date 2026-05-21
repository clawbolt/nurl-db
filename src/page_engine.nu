// nurl-db/src/page_engine.nu — PageV2 internal engine boundary.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/cleaner.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_cache.nu`
$ `nurl-db/src/page_btree.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_checkpoint.nu`
$ `nurl-db/src/page_replay.nu`
$ `nurl-db/src/page_recovery.nu`
$ `nurl-db/src/page_cleaner.nu`
$ `nurl-db/src/read_result.nu`
$ `nurl-db/src/txn.nu`

@ page_engine_default_page_size → i {
    ^ ( page_default_size )
}

@ page_engine_unavailable_error → NurlDbErr {
    ^ @ NurlDbErr { DbEngineUnavailable }
}

@ page_engine_recover_home s home i page_size → !PageCatalog NurlDbErr {
    ^ ( page_replay_recover_home home page_size )
}

@ page_engine_new_catalog → !PageCatalog NurlDbErr {
    ^ ( page_catalog_new ( page_engine_default_page_size ) )
}

@ page_engine_database_id PageCatalog catalog s name → ?i {
    ^ ( page_catalog_database_id catalog name )
}

@ page_engine_next_db_id PageCatalog catalog → i {
    ^ ( page_catalog_next_db_id catalog )
}

@ page_engine_next_txn_id PageCatalog catalog → i {
    ^ ( page_catalog_next_txn_id catalog )
}

@ page_engine_open_database PageCatalog catalog LogManager log s name → !i NurlDbErr {
    : ?i existing_id ( page_catalog_database_id catalog name )
    ?? existing_id {
        T id → ^ @ !i NurlDbErr { T id }
        F _ → {}
    }
    : i id ( page_catalog_next_db_id catalog )
    : ( Vec u ) payload ( format_payload_db_create id name )
    : !i NurlDbErr append_r ( log_append_record log ( ndb_record_db_create ) 0 id payload )
    ( vec_free [u] payload )
    ?? append_r {
        F e → {
            ?? e {
                DbDurabilityAmbiguous → ^ @ !i NurlDbErr { F @ NurlDbErr { DbRecoveryRequired } }
                _ → ^ @ !i NurlDbErr { F e }
            }
        }
        T _ → {
            : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog id name )
            ?? ensure_r {
                F e → ^ @ !i NurlDbErr { F e }
                T _ → ^ @ !i NurlDbErr { T id }
            }
        }
    }
}

@ page_engine_apply_put PageCatalog catalog i db_id ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    ^ ( page_catalog_put catalog db_id key value )
}

@ page_engine_apply_delete PageCatalog catalog i db_id ( Vec u ) key → !b NurlDbErr {
    ^ ( page_catalog_delete catalog db_id key )
}

@ page_engine_get PageCatalog catalog i db_id ( Vec u ) key → ?( Vec u ) {
    ^ ( page_catalog_get catalog db_id key )
}

@ page_engine_get_checked PageCatalog catalog i db_id ( Vec u ) key → !DbValue NurlDbErr {
    ^ ( page_catalog_get_checked catalog db_id key )
}

@ page_engine_count PageCatalog catalog i db_id → i {
    ^ ( page_catalog_count catalog db_id )
}

@ page_engine_database_count PageCatalog catalog → i {
    ^ ( page_catalog_db_count catalog )
}

@ page_engine_visible_exists PageCatalog catalog i db_id ( Vec u ) key → b {
    : ?( Vec u ) got ( page_catalog_get catalog db_id key )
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

@ page_engine_projected_count_after_put PageCatalog catalog i db_id ( Vec TxnWrite ) writes ( Vec u ) key → i {
    : ~ i projected ( page_catalog_count catalog db_id )
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? & == . w db_id db_id ! ( bytes_eq . w key key ) {
                    : b base_exists ( page_engine_visible_exists catalog db_id . w key )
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
    ? ! ( page_engine_visible_exists catalog db_id key ) {
        = projected + projected 1
    } {}
    ^ projected
}

@ __page_engine_int_vec_contains ( Vec i ) values i needle → b {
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

@ page_engine_writer_gates_exit PageCatalog catalog ( Vec i ) db_ids → v {
    : i n ( vec_len [i] db_ids )
    : ~ i k 0
    ~ < k n {
        : ?i got ( vec_get [i] db_ids k )
        ?? got {
            T db_id → {
                : ?PageBtree tree_opt ( page_catalog_tree catalog db_id )
                ?? tree_opt {
                    T tree → ( page_cache_writer_exit_exclusive ( page_btree_cache tree ) )
                    F _ → {}
                }
            }
            F _ → {}
        }
        = k + k 1
    }
}

@ page_engine_writer_gates_enter PageCatalog catalog ( Vec TxnWrite ) writes ( Vec i ) acquired_db_ids → !v NurlDbErr {
    : i n ( vec_len [TxnWrite] writes )
    : ~ i k 0
    ~ < k n {
        : ?TxnWrite got ( vec_get [TxnWrite] writes k )
        ?? got {
            T w → {
                ? ! ( __page_engine_int_vec_contains acquired_db_ids . w db_id ) {
                    : ?PageBtree tree_opt ( page_catalog_tree catalog . w db_id )
                    ?? tree_opt {
                        T tree → {
                            : !v NurlDbErr gate_r ( page_cache_writer_enter_exclusive ( page_btree_cache tree ) )
                            ?? gate_r {
                                T _ → ( vec_push [i] acquired_db_ids . w db_id )
                                F e → {
                                    ( page_engine_writer_gates_exit catalog acquired_db_ids )
                                    ^ @ !v NurlDbErr { F e }
                                }
                            }
                        }
                        F _ → {
                            ( page_engine_writer_gates_exit catalog acquired_db_ids )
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

@ page_engine_checkpoint_home PageCatalog catalog LogManager log s home i next_txn_id → !i NurlDbErr {
    ( page_catalog_set_next_txn_id catalog next_txn_id )
    ^ ( page_checkpoint_publish_home catalog log home )
}

@ page_engine_clean_home s home PageCatalog catalog i checkpoint_lsn → !CleanerStats NurlDbErr {
    ^ ( page_cleaner_clean_home home catalog checkpoint_lsn )
}
