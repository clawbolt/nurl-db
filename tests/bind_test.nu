$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_bind_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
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

@ print_str_get Database db s key s label → v {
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

@ print_int_get Database db i key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?i got ( database_get_int db key )
    ?? got {
        T value → ( nurl_print ( nurl_str_int value ) )
        F _ → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ print_raw_get Database db ( Vec u ) key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( database_get db key )
    ?? got {
        T value → {
            : String hx ( bytes_to_hex value )
            ( nurl_print ( string_data hx ) )
            ( string_free hx )
            ( vec_free [u] value )
        }
        F empty → {
            ( vec_free [u] empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ print_int_cursor Database db s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : Cursor cur ( cursor_open db )
    : ~ b first T
    : ~ b ok ( cursor_first cur )
    ~ ok {
        : ?( Vec u ) key_opt ( cursor_key cur )
        ?? key_opt {
            T key → {
                : ?i decoded ( ndb_unbind_int key )
                ?? decoded {
                    T n → {
                        ? first { = first F } { ( nurl_print `,` ) }
                        ( nurl_print ( nurl_str_int n ) )
                    }
                    F _ → {}
                }
                ( vec_free [u] key )
            }
            F empty → ( vec_free [u] empty )
        }
        = ok ( cursor_next cur )
    }
    ( cursor_free cur )
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_bind_test`
    ( cleanup_bind_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
                T db → {
                    : !v NurlDbErr ps ( database_put_str db `text` `cafe-value` )
                    ?? ps { T _ → ( nurl_print `put-str ok\n` ) F e → { ( nurl_print `put-str ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    ( print_str_get db `text` `get-str` )
                    : !b NurlDbErr ds ( database_delete_str db `text` )
                    ?? ds {
                        T ok → {
                            ( nurl_print `delete-str ` )
                            ( nurl_print ? ok `T` `F` )
                            ( nurl_print `\n` )
                        }
                        F e → { ( nurl_print `delete-str ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    ( print_str_get db `text` `get-str-after-delete` )

                    : ( Vec u ) raw_key ( bytes_from_str `raw` )
                    : ( Vec u ) raw_value ( vec_with_cap [u] 3 )
                    ( vec_push [u] raw_value # u 0 )
                    ( vec_push [u] raw_value # u 255 )
                    ( vec_push [u] raw_value # u 65 )
                    : !v NurlDbErr pr ( database_put db raw_key raw_value )
                    ?? pr { T _ → {} F _ → {} }
                    ( print_raw_get db raw_key `raw-get` )
                    ( vec_free [u] raw_key )
                    ( vec_free [u] raw_value )

                    : !v NurlDbErr p10 ( database_put_int db 10 100 )
                    : !v NurlDbErr p1 ( database_put_int db 1 10 )
                    : !v NurlDbErr p2 ( database_put_int db 2 20 )
                    ?? p10 { T _ → {} F _ → {} }
                    ?? p1 { T _ → {} F _ → {} }
                    ?? p2 { T _ → {} F _ → {} }
                    ( print_int_get db 10 `get-int-10` )
                    ( print_int_cursor db `int-order` )
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }
    ( env_config_free cfg )
    ( cleanup_bind_dir dir )
    ^ 0
}
