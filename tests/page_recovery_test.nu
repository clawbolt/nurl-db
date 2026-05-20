$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_recovery_dir s dir → v {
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

@ print_catalog_get s label PageCatalog catalog i db_id ( Vec u ) key → v {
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

@ append_db_create LogManager log PageCatalog catalog i db_id s name → !v NurlDbErr {
    : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog db_id name )
    ?? ensure_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    : ( Vec u ) payload ( format_payload_db_create db_id name )
    : !i NurlDbErr lsn_r ( log_append_record log ( ndb_record_db_create ) 0 db_id payload )
    ( vec_free [u] payload )
    ?? lsn_r {
        T _ → ^ @ !v NurlDbErr { T 0 }
        F e → ^ @ !v NurlDbErr { F e }
    }
}

@ append_put LogManager log PageCatalog catalog i txn_id i db_id ( Vec u ) key ( Vec u ) value b apply_now → !v NurlDbErr {
    : ( Vec u ) payload ( format_payload_put key value )
    : !i NurlDbErr lsn_r ( log_append_record log ( ndb_record_put ) txn_id db_id payload )
    ( vec_free [u] payload )
    ?? lsn_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            ? apply_now {
                ^ ( page_catalog_put catalog db_id key value )
            } {}
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ append_empty LogManager log i kind i txn_id → !v NurlDbErr {
    : ( Vec u ) payload ( format_payload_empty )
    : !i NurlDbErr lsn_r ( log_append_record log kind txn_id 0 payload )
    ( vec_free [u] payload )
    ?? lsn_r {
        T _ → ^ @ !v NurlDbErr { T 0 }
        F e → ^ @ !v NurlDbErr { F e }
    }
}

@ main → i {
    : s dir `nurl_db_page_recovery_test_env`
    ( cleanup_page_recovery_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T log → {
            : !PageCatalog NurlDbErr cat_r ( page_catalog_new 192 )
            ?? cat_r {
                F e → { ( nurl_print `catalog ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
                T catalog → {
                    : ( Vec u ) k1 ( bytes_from_str `k1` )
                    : ( Vec u ) k0 ( bytes_from_str `k0` )
                    : ( Vec u ) k2 ( bytes_from_str `k2` )
                    : ( Vec u ) k3 ( bytes_from_str `k3` )
                    : ( Vec u ) v1 ( bytes_from_str `v1` )
                    : ( Vec u ) v0 ( bytes_from_str `v0` )
                    : ( Vec u ) v2 ( bytes_from_str `v2` )
                    : ( Vec u ) v3 ( bytes_from_str `v3` )
                    : !v NurlDbErr cdb ( append_db_create log catalog 1 `main` )
                    : !v NurlDbErr p1 ( append_put log catalog 0 1 k1 v1 T )
                    : !v NurlDbErr tx0b ( append_empty log ( ndb_record_txn_begin ) 6 )
                    : !v NurlDbErr tx0p ( append_put log catalog 6 1 k0 v0 F )
                    ?? cdb { T _ → {} F e → { ( nurl_print `db-create ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    ?? p1 { T _ → {} F e → { ( nurl_print `put1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    ?? tx0b { T _ → {} F _ → {} }
                    ?? tx0p { T _ → {} F _ → {} }
                    : !i NurlDbErr checkpoint_r ( page_catalog_checkpoint catalog log )
                    ?? checkpoint_r {
                        T lsn → { ( nurl_print `checkpoint ` ) ( nurl_print ( nurl_str_int lsn ) ) ( nurl_print `\n` ) }
                        F e → { ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    : !v NurlDbErr tx1b ( append_empty log ( ndb_record_txn_begin ) 7 )
                    : !v NurlDbErr tx1p ( append_put log catalog 7 1 k2 v2 F )
                    : !v NurlDbErr tx0c ( append_empty log ( ndb_record_commit ) 6 )
                    : !v NurlDbErr tx2b ( append_empty log ( ndb_record_txn_begin ) 8 )
                    : !v NurlDbErr tx2p ( append_put log catalog 8 1 k3 v3 F )
                    : !v NurlDbErr tx2c ( append_empty log ( ndb_record_commit ) 8 )
                    ?? tx1b { T _ → {} F _ → {} }
                    ?? tx1p { T _ → {} F _ → {} }
                    ?? tx0c { T _ → {} F _ → {} }
                    ?? tx2b { T _ → {} F _ → {} }
                    ?? tx2p { T _ → {} F _ → {} }
                    ?? tx2c { T _ → {} F _ → {} }
                    : !v NurlDbErr close_r ( log_close log )
                    ?? close_r { T _ → {} F _ → {} }
                    ( page_catalog_free catalog )

                    : !PageCatalog NurlDbErr recovered_r ( page_recover_home dir 192 )
                    ?? recovered_r {
                        F e → { ( nurl_print `recover ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                        T recovered → {
                            ( nurl_print `recovered-dbs ` )
                            ( nurl_print ( nurl_str_int ( page_catalog_db_count recovered ) ) )
                            ( nurl_print ` count ` )
                            ( nurl_print ( nurl_str_int ( page_catalog_count recovered 1 ) ) )
                            ( nurl_print `\n` )
                            ( print_catalog_get `k0` recovered 1 k0 )
                            ( print_catalog_get `k1` recovered 1 k1 )
                            ( print_catalog_get `k2` recovered 1 k2 )
                            ( print_catalog_get `k3` recovered 1 k3 )
                            ( page_catalog_free recovered )
                        }
                    }
                    ( vec_free [u] k0 )
                    ( vec_free [u] k1 )
                    ( vec_free [u] k2 )
                    ( vec_free [u] k3 )
                    ( vec_free [u] v0 )
                    ( vec_free [u] v1 )
                    ( vec_free [u] v2 )
                    ( vec_free [u] v3 )
                }
            }
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_recovery_dir dir )
    ^ 0
}
