$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_freelist_checkpoint_dir s dir → v {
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

@ freelist_key i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `fk` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ freelist_value i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `value` )
    ( bytes_push_int val n )
    ^ val
}

@ seed_freelist_catalog PageCatalog catalog i db_id i count → !v NurlDbErr {
    : ~ i i 0
    ~ < i count {
        : ( Vec u ) key ( freelist_key i )
        : ( Vec u ) val ( freelist_value i )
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

@ main → i {
    : s dir `nurl_db_page_freelist_checkpoint_test`
    ( cleanup_page_freelist_checkpoint_dir dir )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default dir )
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → {
            ( nurl_print `log ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T log → {
            : !PageCatalog NurlDbErr cat_r ( page_catalog_new 192 )
            ?? cat_r {
                F e → {
                    ( nurl_print `catalog ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T catalog → {
                    : !v NurlDbErr ensured ( page_catalog_ensure_db catalog 1 `main` )
                    ?? ensured { F e → { ( nurl_print `ensure ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    : !v NurlDbErr seeded ( seed_freelist_catalog catalog 1 12 )
                    ?? seeded { F e → { ( nurl_print `seed ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T _ → {} }

                    : !i NurlDbErr cp1 ( page_catalog_checkpoint_home catalog log dir )
                    ?? cp1 { F e → { ( nurl_print `checkpoint1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → {} }
                    : i free_after_first ( page_catalog_free_page_count catalog )
                    : i retired_after_first ( page_catalog_retired_page_count catalog )
                    ( nurl_print `after-first free ` )
                    ( nurl_print ( nurl_str_int free_after_first ) )
                    ( nurl_print ` retired ` )
                    ( nurl_print ( nurl_str_int retired_after_first ) )
                    ( nurl_print `\n` )
                    ? <= free_after_first 0 { = exit_code 6 } {}
                    ? != retired_after_first 0 { = exit_code 7 } {}

                    : ( Vec u ) k00 ( freelist_key 0 )
                    : !b NurlDbErr del_r ( page_catalog_delete catalog 1 k00 )
                    ( vec_free [u] k00 )
                    ?? del_r { F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 } T removed → ? removed {} { = exit_code 9 } }
                    : i retired_before_second ( page_catalog_retired_page_count catalog )
                    ( nurl_print `before-second retired ` )
                    ( nurl_print ( nurl_str_int retired_before_second ) )
                    ( nurl_print `\n` )
                    ? <= retired_before_second 0 { = exit_code 10 } {}

                    : !i NurlDbErr cp2 ( page_catalog_checkpoint_home catalog log dir )
                    ?? cp2 { F e → { ( nurl_print `checkpoint2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 11 } T _ → {} }
                    : i free_after_second ( page_catalog_free_page_count catalog )
                    : i retired_after_second ( page_catalog_retired_page_count catalog )
                    ( nurl_print `after-second free ` )
                    ( nurl_print ( nurl_str_int free_after_second ) )
                    ( nurl_print ` retired ` )
                    ( nurl_print ( nurl_str_int retired_after_second ) )
                    ( nurl_print `\n` )
                    ? | <= free_after_second 0 != retired_after_second 0 { = exit_code 12 } {}

                    : !v NurlDbErr close_log ( log_close log )
                    ?? close_log { F e → { ( nurl_print `close-log ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 } T _ → {} }
                    ( page_catalog_free catalog )

                    : !PageCatalog NurlDbErr recovered_r ( page_recover_home dir 192 )
                    ?? recovered_r {
                        F e → {
                            ( nurl_print `recover ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 14
                        }
                        T recovered → {
                            : i recovered_free ( page_catalog_free_page_count recovered )
                            ( nurl_print `recovered-free ` )
                            ( nurl_print ( nurl_str_int recovered_free ) )
                            ( nurl_print `\n` )
                            ? <= recovered_free 0 { = exit_code 15 } {}
                            ( page_catalog_free recovered )
                        }
                    }
                }
            }
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_freelist_checkpoint_dir dir )
    ^ exit_code
}
