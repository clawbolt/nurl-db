$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_cursor_dir s dir → v {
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

@ print_hex ( Vec u ) bytes → v {
    : String hx ( bytes_to_hex bytes )
    ( nurl_print ( string_data hx ) )
    ( string_free hx )
}

@ print_cursor_pair Cursor cur s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) key_opt ( cursor_key cur )
    : ?( Vec u ) val_opt ( cursor_value cur )
    ?? key_opt {
        T key → {
            ( print_hex key )
            ( vec_free [u] key )
        }
        F → ( nurl_print `none` )
    }
    ( nurl_print `=` )
    ?? val_opt {
        T value → {
            ( print_hex value )
            ( vec_free [u] value )
        }
        F → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_cursor_test`
    ( cleanup_cursor_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }

    : ( Vec u ) ka ( bytes_from_str `a` )
    : ( Vec u ) kaa ( bytes_from_str `aa` )
    : ( Vec u ) kb ( bytes_from_str `b` )
    : ( Vec u ) kc ( bytes_from_str `c` )
    : ( Vec u ) kab ( bytes_from_str `ab` )
    : ( Vec u ) kz ( bytes_from_str `z` )
    : ( Vec u ) va ( bytes_from_str `1` )
    : ( Vec u ) vaa ( bytes_from_str `2` )
    : ( Vec u ) vb ( bytes_from_str `3` )
    : ( Vec u ) vc ( bytes_from_str `4` )

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T db → {
                    : !v NurlDbErr p1 ( database_put db kb vb )
                    ?? p1 { T _ → {} F _ → {} }
                    : !v NurlDbErr p2 ( database_put db ka va )
                    ?? p2 { T _ → {} F _ → {} }
                    : !v NurlDbErr p3 ( database_put db kc vc )
                    ?? p3 { T _ → {} F _ → {} }
                    : !v NurlDbErr p4 ( database_put db kaa vaa )
                    ?? p4 { T _ → {} F _ → {} }

                    : Cursor cur ( cursor_open db )
                    : b ok ( cursor_first cur )
                    ~ ok {
                        ( print_cursor_pair cur `walk` )
                        = ok ( cursor_next cur )
                    }
                    : b seek_ab ( cursor_seek cur kab )
                    ( nurl_print `seek-ab ` )
                    ( nurl_print ? seek_ab `T` `F` )
                    ( nurl_print `\n` )
                    ? seek_ab { ( print_cursor_pair cur `seek-ab-at` ) } {}
                    : b seek_aa ( cursor_seek cur kaa )
                    ( nurl_print `seek-aa ` )
                    ( nurl_print ? seek_aa `T` `F` )
                    ( nurl_print `\n` )
                    ? seek_aa { ( print_cursor_pair cur `seek-aa-at` ) } {}
                    : b seek_z ( cursor_seek cur kz )
                    ( nurl_print `seek-z ` )
                    ( nurl_print ? seek_z `T` `F` )
                    ( nurl_print `\n` )
                    : b seek_c ( cursor_seek cur kc )
                    ? seek_c {
                        : b prev_ok ( cursor_prev cur )
                        ( nurl_print `prev-from-c ` )
                        ( nurl_print ? prev_ok `T` `F` )
                        ( nurl_print `\n` )
                        ? prev_ok { ( print_cursor_pair cur `prev-at` ) } {}
                    } {}
                    ( cursor_free cur )
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }

    ( vec_free [u] ka )
    ( vec_free [u] kaa )
    ( vec_free [u] kb )
    ( vec_free [u] kc )
    ( vec_free [u] kab )
    ( vec_free [u] kz )
    ( vec_free [u] va )
    ( vec_free [u] vaa )
    ( vec_free [u] vb )
    ( vec_free [u] vc )
    ( env_config_free cfg )
    ( cleanup_cursor_dir dir )
    ^ 0
}
