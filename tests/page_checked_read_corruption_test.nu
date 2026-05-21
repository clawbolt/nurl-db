$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_checked_read_corruption_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) { : !v IoErr _ ( file_delete ( string_data p ) ) } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) { : !v IoErr _ ( file_delete ( string_data page_path ) ) } {}
    ( string_free page_path )
    ? ( file_exists dir ) { : !v IoErr _ ( dir_remove dir ) } {}
}

@ main → i {
    : s dir `nurl_db_page_checked_read_corruption_test`
    ( cleanup_page_checked_read_corruption_dir dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `key` `value` )
                    ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    ? == exit_code 0 {
                        : ?PageBtree tree_opt ( __database_page_tree db )
                        ?? tree_opt {
                            F _ → = exit_code 4
                            T tree → {
                                : i root_id ( page_btree_root_page_id tree )
                                : ( Vec u ) bad_payload ( bytes_from_str `bad-root` )
                                : Page bad @ Page { root_id ( page_kind_overflow ) 0 bad_payload }
                                : !v NurlDbErr bad_r ( page_cache_insert_dirty ( page_btree_cache tree ) bad )
                                ( vec_free [u] bad_payload )
                                ?? bad_r { F e → { ( nurl_print `corrupt-live ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → {} }

                                : ( Vec u ) key ( bytes_from_str `key` )
                                : ?( Vec u ) unchecked ( database_get db key )
                                ?? unchecked {
                                    T value → {
                                        ( vec_free [u] value )
                                        = exit_code 6
                                    }
                                    F empty → ( vec_free [u] empty )
                                }
                                : !DbValue NurlDbErr checked ( database_get_checked db key )
                                ?? checked {
                                    T value → {
                                        ( db_value_free value )
                                        = exit_code 7
                                    }
                                    F e → {
                                        ( nurl_print `checked-get ` )
                                        ( nurl_print ( ndb_err_msg e ) )
                                        ( nurl_print `\n` )
                                        ?? e { DbBadPageType → {} _ → = exit_code 8 }
                                    }
                                }
                                : !Cursor NurlDbErr cur_r ( cursor_open_checked db )
                                ?? cur_r {
                                    T cur → {
                                        ( cursor_free cur )
                                        = exit_code 9
                                    }
                                    F e → {
                                        ( nurl_print `checked-cursor ` )
                                        ( nurl_print ( ndb_err_msg e ) )
                                        ( nurl_print `\n` )
                                        ?? e { DbBadPageType → {} _ → = exit_code 10 }
                                    }
                                }
                                ( vec_free [u] key )
                            }
                        }
                    } {}
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }

    ( env_config_free cfg )
    ( cleanup_page_checked_read_corruption_dir dir )
    ^ exit_code
}
