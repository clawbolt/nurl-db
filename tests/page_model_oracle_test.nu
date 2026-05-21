$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_model_oracle_dir s dir → v {
    : ~ i k 0
    ~ < k 64 {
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

@ oracle_model_new → ( Vec i ) {
    : ( Vec i ) model ( vec_new [i] )
    : ~ i k 0
    ~ < k 8 {
        ( vec_push [i] model -1 )
        = k + k 1
    }
    ^ model
}

@ oracle_model_get ( Vec i ) model i idx → i {
    : ?i got ( vec_get [i] model idx )
    ?? got { T value → ^ value F _ → {} }
    ^ -1
}

@ oracle_model_set ( Vec i ) model i idx i value → v {
    ( vec_set [i] model idx value )
}

@ oracle_key i idx → String {
    : String key ( string_from `k` )
    ( string_push_int key idx )
    ^ key
}

@ oracle_value i value → String {
    : String out ( string_from `v` )
    ( string_push_int out value )
    ^ out
}

@ oracle_put Database db ( Vec i ) model i idx i value → !v NurlDbErr {
    : String key ( oracle_key idx )
    : String val ( oracle_value value )
    : !v NurlDbErr put_r ( database_put_str db ( string_data key ) ( string_data val ) )
    ( string_free key )
    ( string_free val )
    ?? put_r {
        T _ → {
            ( oracle_model_set model idx value )
            ^ @ !v NurlDbErr { T 0 }
        }
        F e → ^ @ !v NurlDbErr { F e }
    }
}

@ oracle_delete Database db ( Vec i ) model i idx → !v NurlDbErr {
    : String key ( oracle_key idx )
    : !b NurlDbErr del_r ( database_delete_str db ( string_data key ) )
    ( string_free key )
    ?? del_r {
        T _ → {
            ( oracle_model_set model idx -1 )
            ^ @ !v NurlDbErr { T 0 }
        }
        F e → ^ @ !v NurlDbErr { F e }
    }
}

@ oracle_tx_put Database db Environment env ( Vec i ) model i idx i value b commit_it → !v NurlDbErr {
    : !Transaction NurlDbErr tx_r ( transaction_begin env )
    ?? tx_r {
        F e → ^ @ !v NurlDbErr { F e }
        T tx → {
            : String key ( oracle_key idx )
            : String val ( oracle_value value )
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
                        ( oracle_model_set model idx value )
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

@ oracle_model_count ( Vec i ) model → i {
    : ~ i count 0
    : ~ i k 0
    ~ < k 8 {
        ? >= ( oracle_model_get model k ) 0 { = count + count 1 } {}
        = k + k 1
    }
    ^ count
}

@ oracle_cursor_count Database db → i {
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

@ oracle_assert Database db ( Vec i ) model s label → i {
    : ~ i failures 0
    : i expected_count ( oracle_model_count model )
    : i actual_count ( database_count db )
    : i cursor_count ( oracle_cursor_count db )
    ( nurl_print label )
    ( nurl_print ` count ` )
    ( nurl_print ( nurl_str_int actual_count ) )
    ( nurl_print ` cursor ` )
    ( nurl_print ( nurl_str_int cursor_count ) )
    ( nurl_print `\n` )
    ? != actual_count expected_count { = failures + failures 1 } {}
    ? != cursor_count expected_count { = failures + failures 1 } {}
    : ~ i k 0
    ~ < k 8 {
        : i expected ( oracle_model_get model k )
        : String key ( oracle_key k )
        : ?String got ( database_get_str db ( string_data key ) )
        ( string_free key )
        ?? got {
            T value → {
                ? < expected 0 {
                    = failures + failures 1
                } {
                    : String want ( oracle_value expected )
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

@ main → i {
    : s dir `nurl_db_page_model_oracle_test`
    ( cleanup_page_model_oracle_dir dir )
    : ~ i exit_code 0
    : ( Vec i ) model ( oracle_model_new )
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : EnvConfig cfg ( env_config_default dir )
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
                    : !v NurlDbErr r0 ( oracle_put db model 0 10 )
                    : !v NurlDbErr r1 ( oracle_put db model 1 11 )
                    : !v NurlDbErr r2 ( oracle_tx_put db env model 2 12 T )
                    : !v NurlDbErr r3 ( oracle_tx_put db env model 3 13 F )
                    : !v NurlDbErr r4 ( oracle_delete db model 1 )
                    : !v NurlDbErr r5 ( oracle_put db model 4 14 )
                    : !v NurlDbErr r6 ( oracle_delete db model 0 )
                    ?? r0 { F e → { ( nurl_print `r0 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
                    ?? r1 { F e → { ( nurl_print `r1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T _ → {} }
                    ?? r2 { F e → { ( nurl_print `r2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → {} }
                    ?? r3 { F e → { ( nurl_print `r3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 6 } T _ → {} }
                    ?? r4 { F e → { ( nurl_print `r4 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 } T _ → {} }
                    ?? r5 { F e → { ( nurl_print `r5 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 } T _ → {} }
                    ?? r6 { F e → { ( nurl_print `r6 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 } T _ → {} }
                    ? == exit_code 0 { ( page_case_ledger_record ledger ( page_test_category_logical ) T ) } { ( page_case_ledger_record ledger ( page_test_category_logical ) F ) }
                    : !i NurlDbErr cp ( env_checkpoint env )
                    ?? cp { F e → { ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 } T _ → {} }
                    : i before_failures ( oracle_assert db model `before-reopen` )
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
        : EnvConfig cfg2 ( env_config_default dir )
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
                        : i after_failures ( oracle_assert db2 model `after-reopen` )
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
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 17 } {}
    ( page_case_ledger_free ledger )
    ( cleanup_page_model_oracle_dir dir )
    ^ exit_code
}
