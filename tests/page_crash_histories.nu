$ `nurl-db/src/db.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_crash_history_dir s dir → v {
    : ~ i k 0
    ~ < k 128 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) { : !v IoErr _ ( file_delete ( string_data p ) ) } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) { : !v IoErr _ ( file_delete ( string_data page_path ) ) } {}
    ( string_free page_path )
    : String manifest ( manifest_file_path dir )
    ? ( file_exists ( string_data manifest ) ) { : !v IoErr _ ( file_delete ( string_data manifest ) ) } {}
    ( string_free manifest )
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) { : !v IoErr _ ( dir_remove ( string_data lock_path ) ) } {}
    ( string_free lock_path )
    ? ( file_exists dir ) { : !v IoErr _ ( dir_remove dir ) } {}
}

pub @ page_crash_history_count → i { ^ 4 }

pub @ page_crash_history_name i history → s {
    ? == history 0 { ^ `durable-pending` } {}
    ? == history 1 { ^ `txn-checkpoint` } {}
    ? == history 2 { ^ `clean-heavy` } {}
    ? == history 3 { ^ `multi-db-rootmap` } {}
    ^ `unknown`
}

@ page_crash_history_dir i seed i history → String {
    : String dir ( string_from `nurl_db_page_crash_history_` )
    ( string_push_int dir seed )
    ( string_push_str dir `_` )
    ( string_push_int dir history )
    ^ dir
}

@ page_crash_history_value s prefix i seed i step → String {
    : String value ( string_from prefix )
    ( string_push_str value `-` )
    ( string_push_int value seed )
    ( string_push_str value `-` )
    ( string_push_int value step )
    ^ value
}

@ page_crash_history_expect Database db s key s expected s label → i {
    : ~ i failures 0
    : ?String got ( database_get_str db key )
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ? != ( nurl_str_eq ( string_data value ) expected ) 1 { = failures + failures 1 } {}
            ( string_free value )
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none` )
            ? != ( nurl_str_eq expected `none` ) 1 { = failures + failures 1 } {}
        }
    }
    ( nurl_print `\n` )
    ^ failures
}

@ page_crash_history_expect_count Database db i want s label → i {
    : i got ( database_count db )
    ( nurl_print label ) ( nurl_print ` count=` ) ( nurl_print ( nurl_str_int got ) ) ( nurl_print ` want=` ) ( nurl_print ( nurl_str_int want ) ) ( nurl_print `\n` )
    ? == got want { ^ 0 } {}
    ^ 1
}

@ page_crash_history_cfg s dir i log_file_max → EnvConfig {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg log_file_max log_file_max
    ^ cfg
}

@ page_crash_history_open_main Environment env → !Database NurlDbErr {
    ^ ( env_open_database env `main` )
}

@ page_crash_history_run_durable_pending s dir i seed → i {
    : ~ i failures 0
    : EnvConfig cfg ( page_crash_history_cfg dir 256 )
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( page_crash_history_open_main env )
            ?? db_r {
                T db → {
                    : String durable ( page_crash_history_value `durable` seed 0 )
                    : !v NurlDbErr put_r ( database_put_str db `durable` ( string_data durable ) )
                    ?? put_r { F _ → = failures + failures 1 T _ → {} }
                    ( string_free durable )
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr pending_r ( transaction_put_str tx db `pending` `uncommitted` )
                            ?? pending_r { F _ → = failures + failures 1 T _ → {} }
                            ( transaction_free tx )
                        }
                        F _ → = failures + failures 1
                    }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )

    : EnvConfig cfg2 ( page_crash_history_cfg dir 256 )
    : !Environment NurlDbErr reopened ( env_open cfg2 )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( page_crash_history_open_main env2 )
            ?? db2_r {
                T db2 → {
                    : String durable2 ( page_crash_history_value `durable` seed 0 )
                    ? != ( page_crash_history_expect db2 `durable` ( string_data durable2 ) `history0-durable` ) 0 { = failures + failures 1 } {}
                    ( string_free durable2 )
                    ? != ( page_crash_history_expect db2 `pending` `none` `history0-pending` ) 0 { = failures + failures 1 } {}
                    ( database_free db2 )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg2 )
    ^ failures
}

@ page_crash_history_run_txn_checkpoint s dir i seed → i {
    : ~ i failures 0
    : EnvConfig cfg ( page_crash_history_cfg dir 256 )
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr main_r ( env_open_database env `main` )
            : !Database NurlDbErr aux_r ( env_open_database env `aux` )
            ?? main_r {
                T main_db → {
                    ?? aux_r {
                        T aux_db → {
                            : !Transaction NurlDbErr tx_r ( transaction_begin env )
                            ?? tx_r {
                                T tx → {
                                    : !v NurlDbErr put_tx ( transaction_put_str tx main_db `tx-key` `committed` )
                                    ?? put_tx { F _ → = failures + failures 1 T _ → {} }
                                    : !v NurlDbErr commit_r ( transaction_commit tx )
                                    ?? commit_r { F _ → = failures + failures 1 T _ → {} }
                                    ( transaction_free tx )
                                }
                                F _ → = failures + failures 1
                            }
                            : !Transaction NurlDbErr abort_tx_r ( transaction_begin env )
                            ?? abort_tx_r {
                                T abort_tx → {
                                    : !v NurlDbErr put_abort ( transaction_put_str abort_tx aux_db `abort-key` `nope` )
                                    ?? put_abort { F _ → = failures + failures 1 T _ → {} }
                                    : !v NurlDbErr abort_r ( transaction_abort abort_tx )
                                    ?? abort_r { F _ → = failures + failures 1 T _ → {} }
                                    ( transaction_free abort_tx )
                                }
                                F _ → = failures + failures 1
                            }
                            : String aux_value ( page_crash_history_value `aux` seed 1 )
                            : !v NurlDbErr aux_put ( database_put_str aux_db `aux-key` ( string_data aux_value ) )
                            ?? aux_put { F _ → = failures + failures 1 T _ → {} }
                            ( string_free aux_value )
                            : !i NurlDbErr cp ( env_checkpoint env )
                            ?? cp { F _ → = failures + failures 1 T _ → {} }
                            ( database_free aux_db )
                        }
                        F _ → = failures + failures 1
                    }
                    ( database_free main_db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )

    : EnvConfig cfg2 ( page_crash_history_cfg dir 256 )
    : !Environment NurlDbErr reopened ( env_open cfg2 )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr main2_r ( env_open_database env2 `main` )
            : !Database NurlDbErr aux2_r ( env_open_database env2 `aux` )
            ?? main2_r {
                T main2 → {
                    ? != ( page_crash_history_expect main2 `tx-key` `committed` `history1-main-committed` ) 0 { = failures + failures 1 } {}
                    ( database_free main2 )
                }
                F _ → = failures + failures 1
            }
            ?? aux2_r {
                T aux2 → {
                    : String aux_value2 ( page_crash_history_value `aux` seed 1 )
                    ? != ( page_crash_history_expect aux2 `aux-key` ( string_data aux_value2 ) `history1-aux-committed` ) 0 { = failures + failures 1 } {}
                    ( string_free aux_value2 )
                    ? != ( page_crash_history_expect aux2 `abort-key` `none` `history1-abort-missing` ) 0 { = failures + failures 1 } {}
                    ( database_free aux2 )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg2 )
    ^ failures
}

@ page_crash_history_run_clean_heavy s dir i seed → i {
    : ~ i failures 0
    : EnvConfig cfg ( page_crash_history_cfg dir 128 )
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( page_crash_history_open_main env )
            ?? db_r {
                T db → {
                    : ~ i k 0
                    ~ < k 30 {
                        : String value ( page_crash_history_value `clean` seed k )
                        : !v NurlDbErr put_r ( database_put_str db `hot` ( string_data value ) )
                        ( string_free value )
                        ?? put_r { F _ → = failures + failures 1 T _ → {} }
                        = k + k 1
                    }
                    : !i NurlDbErr cp ( env_checkpoint env )
                    ?? cp { F _ → = failures + failures 1 T _ → {} }
                    : !CleanerStats NurlDbErr clean_r ( env_clean env )
                    ?? clean_r { F _ → = failures + failures 1 T _ → {} }
                    ( database_free db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )

    : EnvConfig cfg2 ( page_crash_history_cfg dir 128 )
    : !Environment NurlDbErr reopened ( env_open cfg2 )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( page_crash_history_open_main env2 )
            ?? db2_r {
                T db2 → {
                    : String want ( page_crash_history_value `clean` seed 29 )
                    ? != ( page_crash_history_expect db2 `hot` ( string_data want ) `history2-clean-hot` ) 0 { = failures + failures 1 } {}
                    ( string_free want )
                    ( database_free db2 )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg2 )
    ^ failures
}

@ page_crash_history_run_multi_db s dir i seed → i {
    : ~ i failures 0
    : EnvConfig cfg ( page_crash_history_cfg dir 256 )
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr main_r ( env_open_database env `main` )
            : !Database NurlDbErr aux_r ( env_open_database env `aux` )
            ?? main_r {
                T main_db → {
                    ?? aux_r {
                        T aux_db → {
                            : ~ i k 0
                            ~ < k 10 {
                                : String key ( string_from `k` )
                                ( string_push_int key k )
                                : String main_value ( page_crash_history_value `main` seed k )
                                : String aux_value ( page_crash_history_value `aux` seed k )
                                : !v NurlDbErr main_put ( database_put_str main_db ( string_data key ) ( string_data main_value ) )
                                : !v NurlDbErr aux_put ( database_put_str aux_db ( string_data key ) ( string_data aux_value ) )
                                ?? main_put { F _ → = failures + failures 1 T _ → {} }
                                ?? aux_put { F _ → = failures + failures 1 T _ → {} }
                                ( string_free key )
                                ( string_free main_value )
                                ( string_free aux_value )
                                = k + k 1
                            }
                            : !i NurlDbErr cp ( env_checkpoint env )
                            ?? cp { F _ → = failures + failures 1 T _ → {} }
                            ( database_free aux_db )
                        }
                        F _ → = failures + failures 1
                    }
                    ( database_free main_db )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg )

    : EnvConfig cfg2 ( page_crash_history_cfg dir 256 )
    : !Environment NurlDbErr reopened ( env_open cfg2 )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr main2_r ( env_open_database env2 `main` )
            : !Database NurlDbErr aux2_r ( env_open_database env2 `aux` )
            ?? main2_r {
                T main2 → {
                    ? != ( page_crash_history_expect_count main2 10 `history3-main-count` ) 0 { = failures + failures 1 } {}
                    : String want_main ( page_crash_history_value `main` seed 9 )
                    ? != ( page_crash_history_expect main2 `k9` ( string_data want_main ) `history3-main-k9` ) 0 { = failures + failures 1 } {}
                    ( string_free want_main )
                    ( database_free main2 )
                }
                F _ → = failures + failures 1
            }
            ?? aux2_r {
                T aux2 → {
                    ? != ( page_crash_history_expect_count aux2 10 `history3-aux-count` ) 0 { = failures + failures 1 } {}
                    : String want_aux ( page_crash_history_value `aux` seed 9 )
                    ? != ( page_crash_history_expect aux2 `k9` ( string_data want_aux ) `history3-aux-k9` ) 0 { = failures + failures 1 } {}
                    ( string_free want_aux )
                    ( database_free aux2 )
                }
                F _ → = failures + failures 1
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { F _ → = failures + failures 1 T _ → {} }
        }
        F _ → = failures + failures 1
    }
    ( env_config_free cfg2 )
    ^ failures
}

pub @ page_crash_history_run i seed i history → i {
    : String dir ( page_crash_history_dir seed history )
    ( cleanup_page_crash_history_dir ( string_data dir ) )
    : ~ i failures 0
    ? == history 0 { = failures ( page_crash_history_run_durable_pending ( string_data dir ) seed ) } {}
    ? == history 1 { = failures ( page_crash_history_run_txn_checkpoint ( string_data dir ) seed ) } {}
    ? == history 2 { = failures ( page_crash_history_run_clean_heavy ( string_data dir ) seed ) } {}
    ? == history 3 { = failures ( page_crash_history_run_multi_db ( string_data dir ) seed ) } {}
    ? | < history 0 >= history ( page_crash_history_count ) { = failures + failures 1 } {}
    ( cleanup_page_crash_history_dir ( string_data dir ) )
    ( string_free dir )
    ^ failures
}
