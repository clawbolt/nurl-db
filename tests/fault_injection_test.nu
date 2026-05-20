$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_fault_dir s dir → v {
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

@ print_fault_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ print_fault_get Database db s key s label → v {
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

@ main → i {
    : s dir `nurl_db_fault_injection_test`
    ( cleanup_fault_dir dir )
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
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `lost` `value` )
                            ( print_fault_v `put-before-fault` put_r )
                            ( fault_fail_next ( fault_wal_append ) )
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            ( print_fault_v `commit-fault` commit_r )
                            ( transaction_free tx )
                        }
                        F e → { ( nurl_print `begin ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
        }
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_fault_get db2 `lost` `lost-after-reopen` )
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr opened3 ( env_open cfg )
    ?? opened3 {
        T env3 → {
            : !Database NurlDbErr db3_r ( env_open_database env3 `main` )
            ?? db3_r {
                T db3 → {
                    : !v NurlDbErr keep_r ( database_put_str db3 `kept` `yes` )
                    ( print_fault_v `kept-put` keep_r )
                    ( fault_fail_next ( fault_checkpoint_append ) )
                    : !i NurlDbErr cp_r ( env_checkpoint env3 )
                    ( nurl_print `checkpoint-fault ` )
                    ?? cp_r {
                        T _ → ( nurl_print `ok` )
                        F e → ( nurl_print ( ndb_err_msg e ) )
                    }
                    ( nurl_print `\n` )
                    ( database_free db3 )
                }
                F e → { ( nurl_print `db3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed3 ( env_close env3 )
            ?? closed3 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr reopened4 ( env_open cfg )
    ?? reopened4 {
        T env4 → {
            : !Database NurlDbErr db4_r ( env_open_database env4 `main` )
            ?? db4_r {
                T db4 → {
                    ( print_fault_get db4 `kept` `kept-after-checkpoint-fault` )
                    ( database_free db4 )
                }
                F e → { ( nurl_print `db4 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed4 ( env_close env4 )
            ?? closed4 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `reopen4 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_fault_dir dir )
    ^ 0
}
