$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_lifecycle_dir s dir → v {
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

@ print_page_lifecycle_close s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_lifecycle_test`
    ( cleanup_page_lifecycle_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { NoSync }

    : !Environment NurlDbErr opened1 ( env_open cfg )
    ?? opened1 {
        T env1 → {
            : !Database NurlDbErr db_r ( env_open_database env1 `main` )
            ?? db_r {
                T db → {
                    ( print_page_lifecycle_close `close-with-db` ( env_close env1 ) )
                    ( database_free db )
                    ( print_page_lifecycle_close `close-after-db-free` ( env_close env1 ) )
                }
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
        }
        F e → { ( nurl_print `open1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr opened2 ( env_open cfg )
    ?? opened2 {
        T env2 → {
            : !Transaction NurlDbErr tx_r ( transaction_begin env2 )
            ?? tx_r {
                T tx → {
                    ( print_page_lifecycle_close `close-with-tx` ( env_close env2 ) )
                    ( transaction_free tx )
                    ( print_page_lifecycle_close `close-after-tx-free` ( env_close env2 ) )
                }
                F e → { ( nurl_print `tx ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
        }
        F e → { ( nurl_print `open2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr opened3 ( env_open cfg )
    ?? opened3 {
        T env3 → {
            : !Database NurlDbErr db3_r ( env_open_database env3 `main` )
            ?? db3_r {
                T db3 → {
                    : Cursor cur ( cursor_open db3 )
                    ( print_page_lifecycle_close `close-with-cursor` ( env_close env3 ) )
                    ( cursor_free cur )
                    ( database_free db3 )
                    ( print_page_lifecycle_close `close-after-cursor-free` ( env_close env3 ) )
                }
                F e → { ( nurl_print `db3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
        }
        F e → { ( nurl_print `open3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( env_config_free cfg )
    ( cleanup_page_lifecycle_dir dir )
    ^ 0
}
