$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/int.nu`
$ `stdlib/ext/env.nu`

@ cleanup_page_random_dir s dir → v {
    : ~ i k 0
    ~ < k 128 {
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

@ rand_next i seed → i {
    ^ & + * seed 1103515245 12345 2147483647
}

@ random_key i idx → String {
    : String key ( string_from `rk` )
    ( string_push_int key idx )
    ^ key
}

@ random_value i seed i step → String {
    : String val ( string_from `rv` )
    ( string_push_int val seed )
    ( string_push_str val `-` )
    ( string_push_int val step )
    ^ val
}

@ random_model_new → ( Vec i ) {
    : ( Vec i ) model ( vec_new [i] )
    : ~ i k 0
    ~ < k 8 {
        ( vec_push [i] model -1 )
        = k + k 1
    }
    ^ model
}

@ random_model_get ( Vec i ) model i idx → i {
    : ?i got ( vec_get [i] model idx )
    ?? got { T value → ^ value F _ → {} }
    ^ -1
}

@ random_model_set ( Vec i ) model i idx i value → v {
    ( vec_set [i] model idx value )
}

@ random_model_count ( Vec i ) model → i {
    : ~ i count 0
    : ~ i k 0
    ~ < k 8 {
        ? >= ( random_model_get model k ) 0 { = count + count 1 } {}
        = k + k 1
    }
    ^ count
}

@ random_cursor_count Database db → i {
    : Cursor cur ( cursor_open db )
    : ~ i count 0
    : ~ b ok ( cursor_first cur )
    ~ ok {
        = count + count 1
        = ok ( cursor_next cur )
    }
    ( cursor_free cur )
    ^ count
}

@ random_assert Database db ( Vec i ) model i seed s stage → i {
    : ~ i failures 0
    : i expected_count ( random_model_count model )
    : i actual_count ( database_count db )
    : i cursor_count ( random_cursor_count db )
    ( nurl_print `seed ` )
    ( nurl_print ( nurl_str_int seed ) )
    ( nurl_print ` ` )
    ( nurl_print stage )
    ( nurl_print ` count ` )
    ( nurl_print ( nurl_str_int actual_count ) )
    ( nurl_print ` cursor ` )
    ( nurl_print ( nurl_str_int cursor_count ) )
    ( nurl_print `\n` )
    ? != actual_count expected_count { = failures + failures 1 } {}
    ? != cursor_count expected_count { = failures + failures 1 } {}
    : ~ i k 0
    ~ < k 8 {
        : i expected ( random_model_get model k )
        : String key ( random_key k )
        : ?String got ( database_get_str db ( string_data key ) )
        ( string_free key )
        ?? got {
            T value → {
                ? < expected 0 {
                    = failures + failures 1
                } {
                    : String want ( random_value seed expected )
                    ? != ( nurl_str_eq ( string_data value ) ( string_data want ) ) 1 {
                        = failures + failures 1
                    } {}
                    ( string_free want )
                }
                ( string_free value )
            }
            F empty → {
                ( string_free empty )
                ? >= expected 0 { = failures + failures 1 } {}
            }
        }
        = k + k 1
    }
    ^ failures
}

@ random_put Database db ( Vec i ) model i seed i idx i step → !v NurlDbErr {
    : String key ( random_key idx )
    : String val ( random_value seed step )
    : !v NurlDbErr put_r ( database_put_str db ( string_data key ) ( string_data val ) )
    ( string_free key )
    ( string_free val )
    ?? put_r {
        T _ → {
            ( random_model_set model idx step )
            ^ @ !v NurlDbErr { T 0 }
        }
        F e → ^ @ !v NurlDbErr { F e }
    }
}

@ random_delete Database db ( Vec i ) model i idx → !v NurlDbErr {
    : String key ( random_key idx )
    : !b NurlDbErr del_r ( database_delete_str db ( string_data key ) )
    ( string_free key )
    ?? del_r {
        T _ → {
            ( random_model_set model idx -1 )
            ^ @ !v NurlDbErr { T 0 }
        }
        F e → ^ @ !v NurlDbErr { F e }
    }
}

@ random_tx_put Environment env Database db ( Vec i ) model i seed i idx i step b commit_it → !v NurlDbErr {
    : !Transaction NurlDbErr tx_r ( transaction_begin env )
    ?? tx_r {
        F e → ^ @ !v NurlDbErr { F e }
        T tx → {
            : String key ( random_key idx )
            : String val ( random_value seed step )
            : !v NurlDbErr put_r ( transaction_put_str tx db ( string_data key ) ( string_data val ) )
            ( string_free key )
            ( string_free val )
            ?? put_r {
                F e → {
                    ( transaction_free tx )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {}
            }
            ? commit_it {
                : !v NurlDbErr commit_r ( transaction_commit tx )
                ( transaction_free tx )
                ?? commit_r {
                    T _ → {
                        ( random_model_set model idx step )
                        ^ @ !v NurlDbErr { T 0 }
                    }
                    F e → ^ @ !v NurlDbErr { F e }
                }
            } {
                : !v NurlDbErr abort_r ( transaction_abort tx )
                ( transaction_free tx )
                ?? abort_r {
                    T _ → ^ @ !v NurlDbErr { T 0 }
                    F e → ^ @ !v NurlDbErr { F e }
                }
            }
        }
    }
}

@ run_random_seed i seed → i {
    : String dir ( string_from `nurl_db_page_randomized_ops_` )
    ( string_push_int dir seed )
    ( cleanup_page_random_dir ( string_data dir ) )
    : ( Vec i ) model ( random_model_new )
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default ( string_data dir ) )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg log_file_max 256
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T db → {
                    : ~ i state seed
                    : ~ i step 0
                    ~ < step 40 {
                        = state ( rand_next state )
                        : i idx & state 7
                        : i op & >> state 4 7
                        ? == op 0 {
                            : !v NurlDbErr r ( random_put db model seed idx step )
                            ?? r { F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T ) }
                        } {}
                        ? == op 1 {
                            : !v NurlDbErr r ( random_delete db model idx )
                            ?? r { F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T ) }
                        } {}
                        ? == op 2 {
                            : !v NurlDbErr r ( random_tx_put env db model seed idx step T )
                            ?? r { F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `tx-commit ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T ) }
                        } {}
                        ? == op 3 {
                            : !v NurlDbErr r ( random_tx_put env db model seed idx step F )
                            ?? r { F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `tx-abort ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 6 } T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T ) }
                        } {}
                        ? == op 4 {
                            : !i NurlDbErr r ( env_checkpoint env )
                            ?? r { F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 } T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T ) }
                        } {}
                        ? == op 5 {
                            : !CleanerStats NurlDbErr r ( env_clean env )
                            ?? r { F e → { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) ( nurl_print `clean ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 } T _ → ( page_case_ledger_record ledger ( page_test_category_logical ) T ) }
                        } {}
                        ? == op 6 {
                            : i mid_failures ( random_assert db model seed `mid` )
                            ? == mid_failures 0 { ( page_case_ledger_record ledger ( page_test_category_logical ) T ) } { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) }
                            ? != mid_failures 0 { = exit_code 9 } {}
                        } {}
                        ? == op 7 {
                            : i scan_failures ( random_assert db model seed `scan` )
                            ? == scan_failures 0 { ( page_case_ledger_record ledger ( page_test_category_logical ) T ) } { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) }
                            ? != scan_failures 0 { = exit_code 10 } {}
                        } {}
                        = step + step 1
                    }
                    : i before_failures ( random_assert db model seed `before-reopen` )
                    ? == before_failures 0 { ( page_case_ledger_record ledger ( page_test_category_logical ) T ) } { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) }
                    ? != before_failures 0 { = exit_code 11 } {}
                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 12 } T _ → {} }
        }
    }
    ( env_config_free cfg )

    ? == exit_code 0 {
        : EnvConfig cfg2 ( env_config_default ( string_data dir ) )
        = . cfg2 engine @ StorageEngine { PageV2 }
        = . cfg2 durability @ DurabilityPolicy { Sync }
        = . cfg2 log_file_max 256
        : !Environment NurlDbErr reopened ( env_open cfg2 )
        ?? reopened {
            F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 14 }
                    T db2 → {
                        : i after_failures ( random_assert db2 model seed `after-reopen` )
                        ? == after_failures 0 { ( page_case_ledger_record ledger ( page_test_category_logical ) T ) } { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) }
                        ? != after_failures 0 { = exit_code 15 } {}
                        ( database_free db2 )
                    }
                }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 { F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 16 } T _ → {} }
            }
        }
        ( env_config_free cfg2 )
    } {}

    ( vec_free [i] model )
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 18 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_page_random_dir ( string_data dir ) )
    ( string_free dir )
    ^ exit_code
}

@ main → i {
    : ~ i exit_code 0
    ? > ( env_args_count ) 1 {
        : String seed_arg ( env_arg 1 )
        : !i ParseErr parsed ( int_parse ( string_data seed_arg ) )
        ?? parsed {
            T seed → = exit_code ( run_random_seed seed )
            F _ → {
                ( nurl_print `bad-seed\n` )
                = exit_code 99
            }
        }
        ( string_free seed_arg )
    } {
        ? != ( run_random_seed 17 ) 0 { = exit_code 17 } {}
        ? != ( run_random_seed 42 ) 0 { = exit_code 42 } {}
        ? != ( run_random_seed 99 ) 0 { = exit_code 99 } {}
    }
    ^ exit_code
}
