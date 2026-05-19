$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_basic_dir s dir → v {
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

@ print_get Database db ( Vec u ) key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( database_get db key )
    ?? got {
        T value → {
            ( print_hex value )
            ( vec_free [u] value )
        }
        F → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_basic_ops_test`
    ( cleanup_basic_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }

    : ( Vec u ) k_empty ( bytes_from_str `` )
    : ( Vec u ) v_empty ( bytes_from_str `empty-value` )
    : ( Vec u ) k_bin ( vec_with_cap [u] 3 )
    ( vec_push [u] k_bin # u 0 )
    ( vec_push [u] k_bin # u 1 )
    ( vec_push [u] k_bin # u 255 )
    : ( Vec u ) v_bin ( bytes_from_str `binary` )
    : ( Vec u ) v_bin2 ( bytes_from_str `updated` )
    : ( Vec u ) k_long ( bytes_from_str `long-key-00000000000000000000000000000000` )
    : ( Vec u ) v_long ( bytes_from_str `long-value` )

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T db → {
                    : !v NurlDbErr p1 ( database_put db k_empty v_empty )
                    ?? p1 { T _ → {} F e → { ( nurl_print `put-empty err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    : !v NurlDbErr p2 ( database_put db k_bin v_bin )
                    ?? p2 { T _ → {} F e → { ( nurl_print `put-bin err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    : !v NurlDbErr p3 ( database_put db k_long v_long )
                    ?? p3 { T _ → {} F e → { ( nurl_print `put-long err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    ( print_get db k_empty `get-empty` )
                    ( print_get db k_bin `get-bin` )
                    ( print_get db k_long `get-long` )
                    : !v NurlDbErr p4 ( database_put db k_bin v_bin2 )
                    ?? p4 { T _ → {} F e → { ( nurl_print `put-update err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    ( print_get db k_bin `get-bin-updated` )
                    : !b NurlDbErr d1 ( database_delete db k_empty )
                    ?? d1 {
                        T ok → {
                            ( nurl_print `delete-empty ` )
                            ( nurl_print ? ok `T` `F` )
                            ( nurl_print `\n` )
                        }
                        F e → { ( nurl_print `delete err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    ( print_get db k_empty `get-empty-after-delete` )
                    ( nurl_print `count-before-close ` )
                    ( nurl_print ( nurl_str_int ( database_count db ) ) )
                    ( nurl_print `\n` )
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        F e → { ( nurl_print `reopen err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                F e → { ( nurl_print `db2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T db2 → {
                    ( nurl_print `count-after-reopen ` )
                    ( nurl_print ( nurl_str_int ( database_count db2 ) ) )
                    ( nurl_print `\n` )
                    ( print_get db2 k_bin `reopen-bin` )
                    ( print_get db2 k_empty `reopen-empty` )
                    ( print_get db2 k_long `reopen-long` )
                    ( database_free db2 )
                }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
    }

    ( vec_free [u] k_empty )
    ( vec_free [u] v_empty )
    ( vec_free [u] k_bin )
    ( vec_free [u] v_bin )
    ( vec_free [u] v_bin2 )
    ( vec_free [u] k_long )
    ( vec_free [u] v_long )
    ( env_config_free cfg )
    ( cleanup_basic_dir dir )
    ^ 0
}
