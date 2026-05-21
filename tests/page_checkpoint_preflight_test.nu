$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_checkpoint_preflight_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) {
        : !v IoErr _ ( file_delete ( string_data page_path ) )
    } {}
    ( string_free page_path )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ preflight_value i n → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] n )
    : ~ i k 0
    ~ < k n {
        ( vec_push [u] out # u + 65 & k 15 )
        = k + k 1
    }
    ^ out
}

@ preflight_insert_duplicate_leaf PageBtree tree i page_id → !v NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : ( Vec u ) dup_key ( bytes_from_str `dup` )
    : ( Vec u ) dup_val ( bytes_from_str `duplicate` )
    ( vec_push [PageBtreeEntry] entries @ PageBtreeEntry { dup_key dup_val } )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf entries 0 1 128 )
    ( __page_btree_entries_free entries )
    ?? payload_r {
        F e → ^ @ !v NurlDbErr { F e }
        T payload → {
            : Page leaf @ Page { page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) leaf )
            ( vec_free [u] payload )
            ^ put_r
        }
    }
}

@ preflight_point_root_at_page PageBtree tree i target_page_id → !v NurlDbErr {
    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : ( Vec u ) first_key ( bytes_from_str `dup` )
    ( vec_push [PageBtreeChild] children @ PageBtreeChild { target_page_id first_key } )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal children 128 )
    ( __page_btree_children_free children )
    ?? payload_r {
        F e → ^ @ !v NurlDbErr { F e }
        T payload → {
            : Page root @ Page { ( page_btree_root_page_id tree ) ( page_kind_internal ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) root )
            ( vec_free [u] payload )
            ^ put_r
        }
    }
}

@ page_checkpoint_record_count s dir → i {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home dir )
    ?? scan_r {
        F _ → ^ 0
        T scan → {
            : ~ i count 0
            : ~ i k 0
            ~ < k ( vec_len [NdbRecord] . scan records ) {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → ? == . rec kind ( ndb_record_page_checkpoint ) { = count + count 1 } {}
                    F _ → {}
                }
                = k + k 1
            }
            ( log_scan_result_free scan )
            ^ count
        }
    }
}

@ main → i {
    : s dir `nurl_db_page_checkpoint_preflight_test`
    ( cleanup_page_checkpoint_preflight_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    : ~ i exit_code 0
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → {
            ( nurl_print `log-open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T log → {
            : !PageCatalog NurlDbErr cat_r ( page_catalog_new 128 )
            ?? cat_r {
                F e → {
                    ( nurl_print `catalog-new ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T catalog → {
                    : !v NurlDbErr e1 ( page_catalog_ensure_db catalog 1 `alpha` )
                    : !v NurlDbErr e2 ( page_catalog_ensure_db catalog 2 `beta` )
                    ?? e1 { F e → { ( nurl_print `ensure-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    ?? e2 { F e → { ( nurl_print `ensure-beta ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T _ → {} }
                    ? == exit_code 0 {
                        : ( Vec u ) k1 ( bytes_from_str `a` )
                        : ( Vec u ) k2 ( bytes_from_str `b` )
                        : ( Vec u ) v1 ( preflight_value 160 )
                        : ( Vec u ) v2 ( preflight_value 180 )
                        : !v NurlDbErr p1 ( page_catalog_put catalog 1 k1 v1 )
                        : !v NurlDbErr p2 ( page_catalog_put catalog 2 k2 v2 )
                        ( vec_free [u] k1 )
                        ( vec_free [u] k2 )
                        ( vec_free [u] v1 )
                        ( vec_free [u] v2 )
                        ?? p1 { F e → { ( nurl_print `put-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → {} }
                        ?? p2 { F e → { ( nurl_print `put-beta ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 6 } T _ → {} }
                    } {}
                    ? == exit_code 0 {
                        : ?PageBtree t1_opt ( page_catalog_tree catalog 1 )
                        : ?PageBtree t2_opt ( page_catalog_tree catalog 2 )
                        ?? t1_opt {
                            F _ → = exit_code 7
                            T t1 → {
                                ?? t2_opt {
                                    F _ → = exit_code 8
                                    T t2 → {
                                        : i duplicate_page_id ( page_btree_root_page_id t1 )
                                        : !v NurlDbErr dup_leaf ( preflight_insert_duplicate_leaf t2 duplicate_page_id )
                                        ?? dup_leaf { F e → { ( nurl_print `dup-leaf ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 } T _ → {} }
                                        : !v NurlDbErr bad_root ( preflight_point_root_at_page t2 duplicate_page_id )
                                        ?? bad_root { F e → { ( nurl_print `bad-root ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 } T _ → {} }
                                    }
                                }
                            }
                        }
                    } {}
                    ? == exit_code 0 {
                        : !i NurlDbErr cp ( page_catalog_checkpoint_home catalog log dir )
                        ?? cp {
                            T _ → {
                                ( nurl_print `checkpoint-unexpected-ok\n` )
                                = exit_code 11
                            }
                            F e → {
                                ( nurl_print `checkpoint-preflight ` )
                                ( nurl_print ( ndb_err_msg e ) )
                                ( nurl_print `\n` )
                            }
                        }
                    } {}
                    ( page_catalog_free catalog )
                }
            }
            : !v NurlDbErr close_r ( log_close log )
            ?? close_r { T _ → {} F _ → {} }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : i cp_count ( page_checkpoint_record_count dir )
        ( nurl_print `page-checkpoints ` )
        ( nurl_print ( nurl_str_int cp_count ) )
        ( nurl_print `\n` )
        ? != cp_count 0 { = exit_code 12 } {}
        : String page_path ( page_file_path dir )
        ( nurl_print `page-file-exists ` )
        ( nurl_print ? ( file_exists ( string_data page_path ) ) `T` `F` )
        ( nurl_print `\n` )
        ? ( file_exists ( string_data page_path ) ) { = exit_code 13 } {}
        ( string_free page_path )
    } {}

    ( cleanup_page_checkpoint_preflight_dir dir )
    ^ exit_code
}
