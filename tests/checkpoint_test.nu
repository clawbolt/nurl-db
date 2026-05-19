$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_checkpoint_dir s dir → v {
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

@ print_hex ( Vec u ) bytes → v {
    : String hx ( bytes_to_hex bytes )
    ( nurl_print ( string_data hx ) )
    ( string_free hx )
}

@ print_db_get Database db ( Vec u ) key s label → v {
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
    : s dir `nurl_db_checkpoint_test`
    ( cleanup_checkpoint_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }
    : ( Vec u ) ka ( bytes_from_str `a` )
    : ( Vec u ) kb ( bytes_from_str `b` )
    : ( Vec u ) va ( bytes_from_str `one` )
    : ( Vec u ) vb ( bytes_from_str `two` )

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr p1 ( database_put db ka va )
                    ?? p1 { T _ → {} F e → { ( nurl_print `put-a err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr tp ( transaction_put tx db kb vb )
                            ?? tp { T _ → {} F _ → {} }
                            : !i NurlDbErr blocked ( env_checkpoint env )
                            ( nurl_print `checkpoint-with-lock ` )
                            ?? blocked {
                                T lsn → ( nurl_print ( nurl_str_int lsn ) )
                                F e → ( nurl_print ( ndb_err_msg e ) )
                            }
                            ( nurl_print `\n` )
                            : !v NurlDbErr ab ( transaction_abort tx )
                            ?? ab { T _ → {} F _ → {} }
                            ( transaction_free tx )
                        }
                        F e → { ( nurl_print `tx err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    : !i NurlDbErr cp ( env_checkpoint env )
                    ( nurl_print `checkpoint ` )
                    ?? cp {
                        T lsn → ( nurl_print ( nurl_str_int lsn ) )
                        F e → ( nurl_print ( ndb_err_msg e ) )
                    }
                    ( nurl_print `\n` )
                    : !v NurlDbErr p2 ( database_put db kb vb )
                    ?? p2 { T _ → {} F e → { ( nurl_print `put-b err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                    ( database_free db )
                }
                F e → { ( nurl_print `db err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }

    : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_home dir )
    ?? info_r {
        T info → {
            ( nurl_print `recovery-info records ` )
            ( nurl_print ( nurl_str_int . info record_count ) )
            ( nurl_print ` checkpoint ` )
            ( nurl_print ( nurl_str_int . info latest_checkpoint_lsn ) )
            ( nurl_print ` open ` )
            ( nurl_print ( nurl_str_int . info open_txn_count ) )
            ( nurl_print `\n` )
        }
        F e → { ( nurl_print `recovery-info err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        F e → { ( nurl_print `reopen err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_db_get db2 ka `reopen-a` )
                    ( print_db_get db2 kb `reopen-b` )
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
    }

    ( vec_free [u] ka )
    ( vec_free [u] kb )
    ( vec_free [u] va )
    ( vec_free [u] vb )
    ( env_config_free cfg )
    ( cleanup_checkpoint_dir dir )
    ^ 0
}
