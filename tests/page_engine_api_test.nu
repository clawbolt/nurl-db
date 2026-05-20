$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_engine_api_dir s dir → v {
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

@ print_page_str Database db s key s label → v {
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

@ print_page_int Database db i key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?i got ( database_get_int db key )
    ?? got {
        T value → ( nurl_print ( nurl_str_int value ) )
        F _ → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ page_cursor_count Database db → i {
    : Cursor cur ( cursor_open db )
    : ~ i count 0
    : ~ b ok ( cursor_first cur )
    ~ ok {
        = count + count 1
        = ok ( cursor_next cur )
    }
    ( cursor_free cur )
    ^ count
}

@ main → i {
    : s dir `nurl_db_page_engine_api_test`
    ( cleanup_page_engine_api_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { NoSync }

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `alpha` `one` )
                    : !v NurlDbErr p2 ( database_put_str db `beta` `two` )
                    : !v NurlDbErr pi ( database_put_int db 7 700 )
                    ?? p1 { T _ → {} F _ → {} }
                    ?? p2 { T _ → {} F _ → {} }
                    ?? pi { T _ → {} F _ → {} }
                    ( print_page_str db `alpha` `alpha` )
                    ( print_page_int db 7 `int7` )
                    ( nurl_print `count-before ` )
                    ( nurl_print ( nurl_str_int ( database_count db ) ) )
                    ( nurl_print ` cursor ` )
                    ( nurl_print ( nurl_str_int ( page_cursor_count db ) ) )
                    ( nurl_print `\n` )
                    : !b NurlDbErr del_r ( database_delete_str db `alpha` )
                    ?? del_r {
                        T removed → { ( nurl_print `delete-alpha ` ) ? removed { ( nurl_print `T\n` ) } { ( nurl_print `F\n` ) } }
                        F e → { ( nurl_print `delete-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_page_str db2 `alpha` `reopen-alpha` )
                    ( print_page_str db2 `beta` `reopen-beta` )
                    ( print_page_int db2 7 `reopen-int7` )
                    ( nurl_print `reopen-count ` )
                    ( nurl_print ( nurl_str_int ( database_count db2 ) ) )
                    ( nurl_print ` cursor ` )
                    ( nurl_print ( nurl_str_int ( page_cursor_count db2 ) ) )
                    ( nurl_print `\n` )
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
    }

    ( env_config_free cfg )
    ( cleanup_page_engine_api_dir dir )
    ^ 0
}
