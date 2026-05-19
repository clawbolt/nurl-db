$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`

@ print_hex ( Vec u ) bytes → v {
    : String hx ( bytes_to_hex bytes )
    ( nurl_print ( string_data hx ) )
    ( string_free hx )
}

@ main → i {
    : EnvConfig cfg ( env_config_default `scan-example.ndb.env` )
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open failed: ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `database open failed: ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
                T db → {
                    : ( Vec u ) ka ( bytes_from_str `a` )
                    : ( Vec u ) kb ( bytes_from_str `b` )
                    : ( Vec u ) va ( bytes_from_str `one` )
                    : ( Vec u ) vb ( bytes_from_str `two` )
                    : !v NurlDbErr p1 ( database_put db kb vb )
                    ?? p1 { T _ → {} F _ → {} }
                    : !v NurlDbErr p2 ( database_put db ka va )
                    ?? p2 { T _ → {} F _ → {} }
                    : Cursor cur ( cursor_open db )
                    : b ok ( cursor_first cur )
                    ~ ok {
                        : ?( Vec u ) key_opt ( cursor_key cur )
                        : ?( Vec u ) val_opt ( cursor_value cur )
                        ?? key_opt {
                            T key → {
                                ( print_hex key )
                                ( vec_free [u] key )
                            }
                            F → {}
                        }
                        ( nurl_print `=` )
                        ?? val_opt {
                            T value → {
                                ( print_hex value )
                                ( vec_free [u] value )
                            }
                            F → {}
                        }
                        ( nurl_print `\n` )
                        = ok ( cursor_next cur )
                    }
                    ( cursor_free cur )
                    ( vec_free [u] ka )
                    ( vec_free [u] kb )
                    ( vec_free [u] va )
                    ( vec_free [u] vb )
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }
    ( env_config_free cfg )
    ^ 0
}
