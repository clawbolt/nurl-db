$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_crash_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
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

@ print_crash_get Database db s key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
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

@ crash_reopen_get s dir s key s label → v {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    ( print_crash_get db key label )
                    ( database_free db )
                }
                F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }
    ( env_config_free cfg )
}

@ main → i {
    : s dir `nurl_db_page_crash_matrix_test`
    ( cleanup_page_crash_dir dir )
    ( fault_reset )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr durable_r ( database_put_str db `durable` `yes` )
                    ?? durable_r { T _ → ( nurl_print `durable-put ok\n` ) F e → { ( nurl_print `durable-put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `pending` `no` )
                            ?? put_r { T _ → {} F _ → {} }
                            ( transaction_free tx )
                        }
                        F _ → {}
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( crash_reopen_get dir `durable` `durable-after-reopen` )
    ( crash_reopen_get dir `pending` `pending-after-reopen` )

    : !PageFile NurlDbErr pf_r ( page_file_open dir 128 )
    ?? pf_r {
        T pf → {
            : PageCache cache ( page_cache_new )
            : ( Vec u ) payload ( bytes_from_str `page-data` )
            : Page page @ Page { 0 ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr ins ( page_cache_insert_dirty cache page )
            ( vec_free [u] payload )
            ?? ins { T _ → {} F _ → {} }
            ( fault_fail_next ( fault_page_write ) )
            : !i NurlDbErr flush_r ( page_cache_flush_dirty cache pf )
            ( nurl_print `page-write-fault ` )
            ?? flush_r {
                T _ → ( nurl_print `ok` )
                F e → ( nurl_print ( ndb_err_msg e ) )
            }
            ( nurl_print ` dirty ` )
            ( nurl_print ( nurl_str_int ( page_cache_dirty_count cache ) ) )
            ( nurl_print `\n` )
            ( page_cache_free cache )
            : !v NurlDbErr close_pf ( page_file_close pf )
            ?? close_pf { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `page-file ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_page_crash_dir dir )
    ^ 0
}
