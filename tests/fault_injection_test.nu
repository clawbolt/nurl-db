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
    : String manifest_path ( manifest_file_path dir )
    ? ( file_exists ( string_data manifest_path ) ) {
        : !v IoErr _ ( file_delete ( string_data manifest_path ) )
    } {}
    ( string_free manifest_path )
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) {
        : !v IoErr _ ( dir_remove ( string_data lock_path ) )
    } {}
    ( string_free lock_path )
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

@ print_fault_points → v {
    : ~ i k 0
    ~ < k ( fault_point_count ) {
        ( nurl_print `fault-point ` )
        ( nurl_print ( nurl_str_int k ) )
        ( nurl_print ` ` )
        ( nurl_print ( fault_point_name k ) )
        ( nurl_print `\n` )
        = k + k 1
    }
}

@ main → i {
    : s dir `nurl_db_fault_injection_test`
    ( cleanup_fault_dir dir )
    ( fault_reset )
    ( print_fault_points )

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

    : !Environment NurlDbErr opened5 ( env_open cfg )
    ?? opened5 {
        T env5 → {
            : !Database NurlDbErr db5_r ( env_open_database env5 `main` )
            ?? db5_r {
                T db5 → {
                    : !v NurlDbErr sync_put ( database_put_str db5 `sync-kept` `yes` )
                    ( print_fault_v `sync-put` sync_put )
                    ( fault_fail_next ( fault_checkpoint_sync ) )
                    : !i NurlDbErr sync_cp ( env_checkpoint env5 )
                    ( nurl_print `checkpoint-sync-fault ` )
                    ?? sync_cp {
                        T _ → ( nurl_print `ok` )
                        F e → ( nurl_print ( ndb_err_msg e ) )
                    }
                    ( nurl_print `\n` )
                    ( database_free db5 )
                }
                F e → { ( nurl_print `db5 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed5 ( env_close env5 )
            ?? closed5 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open5 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr reopened6 ( env_open cfg )
    ?? reopened6 {
        T env6 → {
            : !Database NurlDbErr db6_r ( env_open_database env6 `main` )
            ?? db6_r {
                T db6 → {
                    ( print_fault_get db6 `sync-kept` `sync-kept-after-checkpoint-sync-fault` )
                    ( database_free db6 )
                }
                F e → { ( nurl_print `db6 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed6 ( env_close env6 )
            ?? closed6 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `reopen6 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !PageFile NurlDbErr pf_r ( page_file_open dir 128 )
    ?? pf_r {
        T pf → {
            ( fault_fail_next ( fault_page_sync ) )
            : !v NurlDbErr sync_r ( page_file_sync pf )
            ( print_fault_v `page-sync-fault` sync_r )
            : !v NurlDbErr pf_close ( page_file_close pf )
            ?? pf_close { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `page-file ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !Environment NurlDbErr opened7 ( env_open cfg )
    ?? opened7 {
        T env7 → {
            : !Database NurlDbErr db7_r ( env_open_database env7 `main` )
            ?? db7_r {
                T db7 → {
                    : !Transaction NurlDbErr tx_r2 ( transaction_begin env7 )
                    ?? tx_r2 {
                        T tx2 → {
                            : !v NurlDbErr lock_put ( transaction_put_str tx2 db7 `locked` `value` )
                            ( print_fault_v `lock-put` lock_put )
                            ( fault_fail_next ( fault_lock_cleanup ) )
                            : !v NurlDbErr abort_r ( transaction_abort tx2 )
                            ( print_fault_v `lock-cleanup-fault` abort_r )
                            ( transaction_free tx2 )
                        }
                        F e → { ( nurl_print `begin-lock ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    : !Transaction NurlDbErr tx_r3 ( transaction_begin env7 )
                    ?? tx_r3 {
                        T tx3 → {
                            : !v NurlDbErr lock_again ( transaction_put_str tx3 db7 `locked` `after` )
                            ( print_fault_v `lock-after-cleanup-fault` lock_again )
                            : !v NurlDbErr abort3 ( transaction_abort tx3 )
                            ?? abort3 { T _ → {} F _ → {} }
                            ( transaction_free tx3 )
                        }
                        F e → { ( nurl_print `begin-lock2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                    ( database_free db7 )
                }
                F e → { ( nurl_print `db7 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed7 ( env_close env7 )
            ?? closed7 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open7 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : String prod_dir ( string_from `nurl_db_fault_manifest_test` )
    ( cleanup_fault_dir ( string_data prod_dir ) )
    : EnvConfig prod_cfg ( env_config_default ( string_data prod_dir ) )
    = . prod_cfg engine @ StorageEngine { PageV2 }
    = . prod_cfg durability @ DurabilityPolicy { Sync }
    = . prod_cfg production T
    ( fault_fail_next ( fault_manifest_write ) )
    : !Environment NurlDbErr prod_open ( env_open prod_cfg )
    ( nurl_print `manifest-write-fault ` )
    ?? prod_open {
        T prod_env → {
            ( nurl_print `ok` )
            : !v NurlDbErr prod_close ( env_close prod_env )
            ?? prod_close { T _ → {} F _ → {} }
        }
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
    ( env_config_free prod_cfg )
    ( cleanup_fault_dir ( string_data prod_dir ) )
    ( string_free prod_dir )

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_fault_dir dir )
    ^ 0
}
