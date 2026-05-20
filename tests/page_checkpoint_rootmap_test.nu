$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_rootmap_dir s dir → v {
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

@ print_rootmap_get s label PageCatalog catalog i db_id ( Vec u ) key → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( page_catalog_get catalog db_id key )
    ?? got {
        T value → {
            : String s1 ( bytes_to_str value )
            ( nurl_print ( string_data s1 ) )
            ( string_free s1 )
            ( vec_free [u] value )
        }
        F empty → {
            ( vec_free [u] empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_checkpoint_rootmap_test`
    ( cleanup_page_rootmap_dir dir )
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
                    ?? ensured { T _ → {} F _ → = exit_code 3 }
                    : ( Vec u ) a ( bytes_from_str `a` )
                    : ( Vec u ) b ( bytes_from_str `b` )
                    : ( Vec u ) c ( bytes_from_str `c` )
                    : ( Vec u ) one ( bytes_from_str `one` )
                    : ( Vec u ) two ( bytes_from_str `two` )
                    : ( Vec u ) three ( bytes_from_str `three` )
                    : !v NurlDbErr p1 ( page_catalog_put catalog 1 a one )
                    : !v NurlDbErr p2 ( page_catalog_put catalog 1 b two )
                    : !v NurlDbErr p3 ( page_catalog_put catalog 1 c three )
                    ?? p1 { T _ → {} F _ → = exit_code 4 }
                    ?? p2 { T _ → {} F _ → = exit_code 5 }
                    ?? p3 { T _ → {} F _ → = exit_code 6 }
                    : !i NurlDbErr cp ( page_catalog_checkpoint_home catalog log dir )
                    ?? cp {
                        T lsn → {
                            ( nurl_print `rootmap-checkpoint ` )
                            ( nurl_print ( nurl_str_int lsn ) )
                            ( nurl_print `\n` )
                        }
                        F e → {
                            ( nurl_print `rootmap-checkpoint ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 7
                        }
                    }
                    : !v NurlDbErr close_log ( log_close log )
                    ?? close_log { T _ → {} F _ → = exit_code 8 }
                    ( page_catalog_free catalog )
                    : !PageCatalog NurlDbErr recovered_r ( page_recover_home dir 192 )
                    ?? recovered_r {
                        F e → {
                            ( nurl_print `recover ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 9
                        }
                        T recovered → {
                            ( nurl_print `recovered-count ` )
                            ( nurl_print ( nurl_str_int ( page_catalog_count recovered 1 ) ) )
                            ( nurl_print `\n` )
                            ( print_rootmap_get `a` recovered 1 a )
                            ( print_rootmap_get `c` recovered 1 c )
                            ( page_catalog_free recovered )
                        }
                    }
                    ( vec_free [u] a )
                    ( vec_free [u] b )
                    ( vec_free [u] c )
                    ( vec_free [u] one )
                    ( vec_free [u] two )
                    ( vec_free [u] three )
                }
            }
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_rootmap_dir dir )
    ^ exit_code
}
