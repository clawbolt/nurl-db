$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_space_reuse_dir s dir → v {
    : ~ i k 0
    ~ < k 96 {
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

@ space_key i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `sk` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ space_value i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `value-` )
    ( bytes_push_int val n )
    ^ val
}

@ seed_space_catalog PageCatalog catalog i db_id i count → !v NurlDbErr {
    : ~ i i 0
    ~ < i count {
        : ( Vec u ) key ( space_key i )
        : ( Vec u ) val ( space_value i )
        : !v NurlDbErr put_r ( page_catalog_put catalog db_id key val )
        ( vec_free [u] key )
        ( vec_free [u] val )
        ?? put_r {
            F e → ^ @ !v NurlDbErr { F e }
            T _ → {}
        }
        = i + i 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ delete_space_prefix PageCatalog catalog i db_id i count → !v NurlDbErr {
    : ~ i i 0
    ~ < i count {
        : ( Vec u ) key ( space_key i )
        : !b NurlDbErr del_r ( page_catalog_delete catalog db_id key )
        ( vec_free [u] key )
        ?? del_r {
            F e → ^ @ !v NurlDbErr { F e }
            T _ → {}
        }
        = i + i 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ main → i {
    : s dir `nurl_db_page_space_reuse_test`
    ( cleanup_page_space_reuse_dir dir )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg log_file_max 128

    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → { ( nurl_print `log ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T log → {
            : !PageCatalog NurlDbErr cat_r ( page_catalog_new 192 )
            ?? cat_r {
                F e → { ( nurl_print `catalog ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T catalog → {
                    : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog 1 `main` )
                    ?? ensure_r { F e → { ( nurl_print `ensure ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    : !v NurlDbErr seed_r ( seed_space_catalog catalog 1 18 )
                    ?? seed_r { F e → { ( nurl_print `seed ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T _ → {} }
                    : !i NurlDbErr cp1 ( page_catalog_checkpoint_home catalog log dir )
                    ?? cp1 { F e → { ( nurl_print `cp1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → {} }
                    : !v NurlDbErr del_r ( delete_space_prefix catalog 1 8 )
                    ?? del_r { F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 6 } T _ → {} }
                    : !i NurlDbErr cp2 ( page_catalog_checkpoint_home catalog log dir )
                    : ~ i cp2_lsn 0
                    ?? cp2 {
                        F e → { ( nurl_print `cp2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 }
                        T lsn → = cp2_lsn lsn
                    }
                    : !CleanerStats NurlDbErr clean_r ( page_cleaner_clean_home dir catalog cp2_lsn )
                    ?? clean_r {
                        F e → { ( nurl_print `clean ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 }
                        T stats → {
                            ( nurl_print `space-clean free ` )
                            ( nurl_print ( nurl_str_int . stats free_pages ) )
                            ( nurl_print ` page-bytes ` )
                            ( nurl_print ( nurl_str_int . stats page_file_bytes ) )
                            ( nurl_print `\n` )
                            ? <= . stats free_pages 0 { = exit_code 9 } {}
                        }
                    }
                    : i next_before ( page_catalog_next_page_id catalog )
                    : ( Vec u ) reuse_key ( space_key 99 )
                    : ( Vec u ) reuse_val ( bytes_from_str `reuse` )
                    : !v NurlDbErr reuse_put ( page_catalog_put catalog 1 reuse_key reuse_val )
                    ( vec_free [u] reuse_key )
                    ( vec_free [u] reuse_val )
                    ?? reuse_put { F e → { ( nurl_print `reuse-put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 } T _ → {} }
                    : i next_after ( page_catalog_next_page_id catalog )
                    ( nurl_print `next ` )
                    ( nurl_print ( nurl_str_int next_before ) )
                    ( nurl_print `->` )
                    ( nurl_print ( nurl_str_int next_after ) )
                    ( nurl_print `\n` )
                    ? != next_before next_after { = exit_code 11 } {}
                    : !i NurlDbErr cp3 ( page_catalog_checkpoint_home catalog log dir )
                    ?? cp3 { F e → { ( nurl_print `cp3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 12 } T _ → {} }
                    ( page_catalog_free catalog )
                }
            }
            : !v NurlDbErr close_log ( log_close log )
            ?? close_log { F e → { ( nurl_print `close-log ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 } T _ → {} }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : !PageCatalog NurlDbErr recovered_r ( page_recover_home dir 192 )
        ?? recovered_r {
            F e → { ( nurl_print `recover ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 14 }
            T recovered → {
                : ( Vec u ) gone_key ( space_key 0 )
                : ?( Vec u ) gone ( page_catalog_get recovered 1 gone_key )
                ( vec_free [u] gone_key )
                ?? gone {
                    T value → {
                        ( vec_free [u] value )
                        ( nurl_print `deleted resurrected\n` )
                        = exit_code 15
                    }
                    F empty → ( vec_free [u] empty )
                }
                : ( Vec u ) reuse_key2 ( space_key 99 )
                : ?( Vec u ) got ( page_catalog_get recovered 1 reuse_key2 )
                ( vec_free [u] reuse_key2 )
                ?? got {
                    T value → {
                        : String hx ( bytes_to_hex value )
                        ( nurl_print `reuse-value ` )
                        ( nurl_print ( string_data hx ) )
                        ( nurl_print `\n` )
                        ( string_free hx )
                        ( vec_free [u] value )
                    }
                    F empty → {
                        ( vec_free [u] empty )
                        ( nurl_print `reuse-value none\n` )
                        = exit_code 16
                    }
                }
                ( page_catalog_free recovered )
            }
        }
    } {}

    ( cleanup_page_space_reuse_dir dir )
    ^ exit_code
}
