$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_checkpoint_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ print_cp_get s label PageCatalog catalog i db_id ( Vec u ) key → v {
    : ?( Vec u ) got ( page_catalog_get catalog db_id key )
    ( nurl_print label )
    ( nurl_print ` ` )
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
    : s dir `nurl_db_page_checkpoint_test_env`
    ( cleanup_page_checkpoint_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T log → {
            : !PageCatalog NurlDbErr cat_r ( page_catalog_new 192 )
            ?? cat_r {
                F e → { ( nurl_print `catalog ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
                T catalog → {
                    : !v NurlDbErr ensured ( page_catalog_ensure_db catalog 1 `main` )
                    ?? ensured { T _ → {} F _ → {} }
                    : ( Vec u ) db_payload ( format_payload_db_create 1 `main` )
                    : !i NurlDbErr db_lsn ( log_append_record log ( ndb_record_db_create ) 0 1 db_payload )
                    ( vec_free [u] db_payload )
                    ?? db_lsn { T _ → {} F _ → {} }
                    : ( Vec u ) a ( bytes_from_str `a` )
                    : ( Vec u ) b ( bytes_from_str `b` )
                    : ( Vec u ) one ( bytes_from_str `one` )
                    : ( Vec u ) two ( bytes_from_str `two` )
                    : ( Vec u ) p1 ( format_payload_put a one )
                    : !i NurlDbErr put_lsn ( log_append_record log ( ndb_record_put ) 0 1 p1 )
                    ( vec_free [u] p1 )
                    ?? put_lsn { T _ → {} F _ → {} }
                    : !v NurlDbErr apply1 ( page_catalog_put catalog 1 a one )
                    ?? apply1 { T _ → {} F _ → {} }
                    : !i NurlDbErr checkpoint_r ( page_catalog_checkpoint catalog log )
                    ?? checkpoint_r {
                        T lsn → { ( nurl_print `page-checkpoint ` ) ( nurl_print ( nurl_str_int lsn ) ) ( nurl_print `\n` ) }
                        F e → { ( nurl_print `page-checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    : ( Vec u ) p2 ( format_payload_put b two )
                    : !i NurlDbErr put2_lsn ( log_append_record log ( ndb_record_put ) 0 1 p2 )
                    ( vec_free [u] p2 )
                    ?? put2_lsn { T _ → {} F _ → {} }
                    : !v NurlDbErr close_r ( log_close log )
                    ?? close_r { T _ → {} F _ → {} }
                    ( page_catalog_free catalog )
                    : !PageCatalog NurlDbErr recovered_r ( page_recover_home dir 192 )
                    ?? recovered_r {
                        F e → { ( nurl_print `recover ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                        T recovered → {
                            ( nurl_print `latest-page-checkpoint-index ` )
                            : !LogScanResult NurlDbErr scan_r ( log_scan_home dir )
                            ?? scan_r {
                                T scan → {
                                    ( nurl_print ( nurl_str_int ( page_recovery_latest_checkpoint_index scan ) ) )
                                    ( log_scan_result_free scan )
                                }
                                F _ → ( nurl_print `err` )
                            }
                            ( nurl_print `\n` )
                            ( print_cp_get `a` recovered 1 a )
                            ( print_cp_get `b` recovered 1 b )
                            ( page_catalog_free recovered )
                        }
                    }
                    ( vec_free [u] a )
                    ( vec_free [u] b )
                    ( vec_free [u] one )
                    ( vec_free [u] two )
                }
            }
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_checkpoint_dir dir )
    ^ 0
}
