$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_recovery_dir s dir → v {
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
    : s dir `nurl_db_recovery_test`
    ( cleanup_recovery_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }
    : ( Vec u ) k1 ( bytes_from_str `k1` )
    : ( Vec u ) k2 ( bytes_from_str `k2` )
    : ( Vec u ) v1 ( bytes_from_str `v1` )
    : ( Vec u ) v2 ( bytes_from_str `v2` )

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr p1 ( database_put db k1 v1 )
                    ?? p1 { T _ → {} F _ → {} }
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr p2 ( transaction_put tx db k2 v2 )
                            ?? p2 { T _ → {} F _ → {} }
                            ( transaction_free tx )
                        }
                        F _ → {}
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print `db err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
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
                    ( print_db_get db2 k1 `committed-k1` )
                    ( print_db_get db2 k2 `uncommitted-k2` )
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
    }

    : String f0 ( log_file_path dir 0 )
    : ( Vec u ) tail ( bytes_from_str `xyz` )
    : !v IoErr tail_w ( append_file_bytes ( string_data f0 ) tail )
    ( vec_free [u] tail )
    ?? tail_w { T _ → {} F _ → {} }
    : !Environment NurlDbErr partial_open ( env_open cfg )
    ?? partial_open {
        T env3 → {
            : !Database NurlDbErr db3_r ( env_open_database env3 `main` )
            ?? db3_r {
                T db3 → {
                    ( print_db_get db3 k1 `partial-k1` )
                    ( print_db_get db3 k2 `partial-k2` )
                    ( database_free db3 )
                }
                F e → { ( nurl_print `db3 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed3 ( env_close env3 )
            ?? closed3 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `partial open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !DurableFile IoErr cf ( durable_file_open ( string_data f0 ) `r+b` )
    ?? cf {
        T cfh → {
            : ( Vec u ) bad ( vec_with_cap [u] 1 )
            ( vec_push [u] bad # u 123 )
            : !v IoErr wr ( durable_file_write_at cfh 0 bad )
            ( vec_free [u] bad )
            ?? wr { T _ → {} F _ → {} }
            : !v IoErr cl ( durable_file_close cfh )
            ?? cl { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    : !Environment NurlDbErr corrupt_open ( env_open cfg )
    ?? corrupt_open {
        T env4 → {
            ( nurl_print `corrupt unexpected ok\n` )
            : !v NurlDbErr closed4 ( env_close env4 )
            ?? closed4 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `corrupt ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( string_free f0 )
    ( vec_free [u] k1 )
    ( vec_free [u] k2 )
    ( vec_free [u] v1 )
    ( vec_free [u] v2 )
    ( env_config_free cfg )
    ( cleanup_recovery_dir dir )
    ^ 0
}
