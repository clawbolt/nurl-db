$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_wal_dir s dir → v {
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

@ print_wal_get s label PageCatalog catalog i db_id ( Vec u ) key → v {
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

@ append_empty_wal LogManager log i kind i txn_id → v {
    : ( Vec u ) payload ( format_payload_empty )
    : !i NurlDbErr r ( log_append_record log kind txn_id 0 payload )
    ( vec_free [u] payload )
    ?? r { T _ → {} F _ → {} }
}

@ main → i {
    : s dir `nurl_db_page_wal_order_test_env`
    ( cleanup_page_wal_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T log → {
            : ( Vec u ) db_payload ( format_payload_db_create 1 `main` )
            : !i NurlDbErr db_lsn ( log_append_record log ( ndb_record_db_create ) 0 1 db_payload )
            ( vec_free [u] db_payload )
            ?? db_lsn { T _ → {} F _ → {} }
            : ( Vec u ) key ( bytes_from_str `durable` )
            : ( Vec u ) value ( bytes_from_str `yes` )
            ( append_empty_wal log ( ndb_record_txn_begin ) 5 )
            : ( Vec u ) put_payload ( format_payload_put key value )
            : !i NurlDbErr put_lsn ( log_append_record log ( ndb_record_put ) 5 1 put_payload )
            ( vec_free [u] put_payload )
            ?? put_lsn { T _ → {} F _ → {} }
            : !v NurlDbErr close1 ( log_close log )
            ?? close1 { T _ → {} F _ → {} }
            : !PageCatalog NurlDbErr rec1_r ( page_recover_home dir 192 )
            ?? rec1_r {
                T rec1 → {
                    ( print_wal_get `before-commit` rec1 1 key )
                    ( page_catalog_free rec1 )
                }
                F e → { ( nurl_print `recover1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !LogManager NurlDbErr log2_r ( log_open cfg )
            ?? log2_r {
                T log2 → {
                    ( append_empty_wal log2 ( ndb_record_commit ) 5 )
                    : !v NurlDbErr close2 ( log_close log2 )
                    ?? close2 { T _ → {} F _ → {} }
                }
                F _ → {}
            }
            : !PageCatalog NurlDbErr rec2_r ( page_recover_home dir 192 )
            ?? rec2_r {
                T rec2 → {
                    ( print_wal_get `after-commit` rec2 1 key )
                    ( page_catalog_free rec2 )
                }
                F e → { ( nurl_print `recover2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            ( vec_free [u] key )
            ( vec_free [u] value )
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_wal_dir dir )
    ^ 0
}
