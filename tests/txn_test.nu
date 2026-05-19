$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_txn_dir s dir → v {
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

@ print_tx_get Transaction tx Database db ( Vec u ) key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( transaction_get tx db key )
    ?? got {
        T value → {
            ( print_hex value )
            ( vec_free [u] value )
        }
        F → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ print_v_result s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_txn_test`
    ( cleanup_txn_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }

    : ( Vec u ) k1 ( bytes_from_str `k1` )
    : ( Vec u ) k2 ( bytes_from_str `k2` )
    : ( Vec u ) k3 ( bytes_from_str `k3` )
    : ( Vec u ) v1 ( bytes_from_str `v1` )
    : ( Vec u ) v2 ( bytes_from_str `v2` )
    : ( Vec u ) temp ( bytes_from_str `temp` )
    : ( Vec u ) conflict ( bytes_from_str `conflict` )

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T db → {
                    : !v NurlDbErr auto_r ( database_put db k1 v1 )
                    ( print_v_result `autocommit-put` auto_r )
                    ( print_db_get db k1 `db-k1-initial` )

                    : !Transaction NurlDbErr tx1_r ( transaction_begin env )
                    ?? tx1_r {
                        F e → { ( nurl_print `tx1 begin err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                        T tx1 → {
                            : !v NurlDbErr p1 ( transaction_put tx1 db k1 v2 )
                            ( print_v_result `tx1-put` p1 )
                            ( print_tx_get tx1 db k1 `tx1-read-k1` )
                            ( print_db_get db k1 `db-before-commit` )
                            : !v NurlDbErr c1 ( transaction_commit tx1 )
                            ( print_v_result `tx1-commit` c1 )
                            ( transaction_free tx1 )
                        }
                    }
                    ( print_db_get db k1 `db-after-commit` )

                    : !Transaction NurlDbErr tx2_r ( transaction_begin env )
                    ?? tx2_r {
                        F e → { ( nurl_print `tx2 begin err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                        T tx2 → {
                            : !v NurlDbErr p2 ( transaction_put tx2 db k2 temp )
                            ( print_v_result `tx2-put-k2` p2 )
                            : !v NurlDbErr d2 ( transaction_delete tx2 db k1 )
                            ( print_v_result `tx2-delete-k1` d2 )
                            ( print_tx_get tx2 db k1 `tx2-read-k1` )
                            ( print_tx_get tx2 db k2 `tx2-read-k2` )
                            ( print_db_get db k1 `db-before-abort-k1` )
                            ( print_db_get db k2 `db-before-abort-k2` )
                            : !v NurlDbErr a2 ( transaction_abort tx2 )
                            ( print_v_result `tx2-abort` a2 )
                            ( transaction_free tx2 )
                        }
                    }
                    ( print_db_get db k1 `db-after-abort-k1` )
                    ( print_db_get db k2 `db-after-abort-k2` )

                    : !Transaction NurlDbErr txa_r ( transaction_begin env )
                    : !Transaction NurlDbErr txb_r ( transaction_begin env )
                    ?? txa_r {
                        T txa → {
                            ?? txb_r {
                                T txb → {
                                    : !v NurlDbErr pa ( transaction_put txa db k3 conflict )
                                    ( print_v_result `txa-put-k3` pa )
                                    : !v NurlDbErr pb ( transaction_put txb db k3 v1 )
                                    ( print_v_result `txb-conflict` pb )
                                    : !v NurlDbErr aa ( transaction_abort txa )
                                    ( print_v_result `txa-abort` aa )
                                    : !v NurlDbErr pb2 ( transaction_put txb db k3 v1 )
                                    ( print_v_result `txb-after-release` pb2 )
                                    : !v NurlDbErr ab ( transaction_abort txb )
                                    ( print_v_result `txb-abort` ab )
                                    ( transaction_free txb )
                                }
                                F e → { ( nurl_print `txb begin err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                            }
                            ( transaction_free txa )
                        }
                        F e → { ( nurl_print `txa begin err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }

                    : !Transaction NurlDbErr tx3_r ( transaction_begin env )
                    ?? tx3_r {
                        F e → { ( nurl_print `tx3 begin err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                        T tx3 → {
                            : !v NurlDbErr d3 ( transaction_delete tx3 db k1 )
                            ( print_v_result `tx3-delete-k1` d3 )
                            ( print_db_get db k1 `db-before-delete-commit` )
                            : !v NurlDbErr c3 ( transaction_commit tx3 )
                            ( print_v_result `tx3-commit` c3 )
                            ( transaction_free tx3 )
                        }
                    }
                    ( print_db_get db k1 `db-after-delete-commit` )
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
                T db2 → {
                    ( print_db_get db2 k1 `reopen-k1` )
                    ( print_db_get db2 k2 `reopen-k2` )
                    ( print_db_get db2 k3 `reopen-k3` )
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
    }

    ( vec_free [u] k1 )
    ( vec_free [u] k2 )
    ( vec_free [u] k3 )
    ( vec_free [u] v1 )
    ( vec_free [u] v2 )
    ( vec_free [u] temp )
    ( vec_free [u] conflict )
    ( env_config_free cfg )
    ( cleanup_txn_dir dir )
    ^ 0
}
