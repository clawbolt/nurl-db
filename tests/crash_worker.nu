$ `nurl-db/src/db.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/int.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/ext/env.nu`

@ cleanup_crash_worker_dir s dir → v {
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

@ crash_worker_print Database db s key s label → v {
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

@ crash_worker_expect Database db s key s expected s label → i {
    : ~ i failures 0
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ? != ( nurl_str_eq ( string_data value ) expected ) 1 {
                = failures + failures 1
            } {}
            ( string_free value )
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none` )
            ? != ( nurl_str_eq expected `none` ) 1 {
                = failures + failures 1
            } {}
        }
    }
    ( nurl_print `\n` )
    ^ failures
}

@ run_crash_worker_seed i seed → i {
    : String dir_buf ( string_from `nurl_db_crash_worker_env_` )
    ( string_push_int dir_buf seed )
    : s dir ( string_data dir_buf )
    ( cleanup_crash_worker_dir dir )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }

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
                F _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ? != ( crash_worker_expect db2 `durable` `yes` `worker-durable` ) 0 {
                        = exit_code 10
                    } {}
                    ? != ( crash_worker_expect db2 `pending` `none` `worker-pending` ) 0 {
                        = exit_code 11
                    } {}
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 12 }
            }
            : !v NurlDbErr close2 ( env_close env2 )
            ?? close2 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 }
    }

    ( env_config_free cfg )
    ( cleanup_crash_worker_dir dir )
    ( string_free dir_buf )
    ^ exit_code
}

@ main → i {
    : ~ i exit_code 0
    ? > ( env_args_count ) 1 {
        : String seed_arg ( env_arg 1 )
        : !i ParseErr parsed ( int_parse ( string_data seed_arg ) )
        ?? parsed {
            T seed → = exit_code ( run_crash_worker_seed seed )
            F _ → {
                ( nurl_print `bad-seed\n` )
                = exit_code 99
            }
        }
        ( string_free seed_arg )
    } {
        : ~ i k 0
        ~ < k 5 {
            : i seed + 17 * k 25
            : i rc ( run_crash_worker_seed seed )
            ? != rc 0 { = exit_code rc } {}
            = k + k 1
        }
    }
    ^ exit_code
}
