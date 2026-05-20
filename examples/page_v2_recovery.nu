$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_v2_recovery s dir → v {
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

@ print_page_v2_recovery Database db s key s label → v {
    ( nurl_print label )
    ( nurl_print `=` )
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ( string_free value )
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `page-v2-recovery-example.ndb.env`
    ( cleanup_page_v2_recovery dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `durable` `yes` )
                    ?? put_r { T _ → {} F _ → {} }
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr pending_r ( transaction_put_str tx db `pending` `no` )
                            ?? pending_r { T _ → {} F _ → {} }
                            ( transaction_free tx )
                        }
                        F _ → {}
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print `database failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_page_v2_recovery db2 `durable` `durable` )
                    ( print_page_v2_recovery db2 `pending` `pending` )
                    ( database_free db2 )
                }
                F e → { ( nurl_print `database reopen failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `reopen failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( env_config_free cfg )
    ( cleanup_page_v2_recovery dir )
    ^ 0
}
