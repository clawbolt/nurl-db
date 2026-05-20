$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_production_bounds_dir s dir → v {
    : ~ i k 0
    ~ < k 16 {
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

@ bounds_bytes i n u fill → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] n )
    : ~ i k 0
    ~ < k n {
        ( vec_push [u] out fill )
        = k + k 1
    }
    ^ out
}

@ expect_bounds_v s label !v NurlDbErr r b want_ok → i {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → {
            ( nurl_print `ok\n` )
            ? want_ok { ^ 0 } {}
            ^ 1
        }
        F e → {
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ? want_ok { ^ 2 } {}
            ?? e { DbProductionProfile → ^ 0 _ → ^ 3 }
        }
    }
}

@ seed_catalog_to_profile_limit Environment env Database db → i {
    : *EnvState st # *EnvState . env ctl
    : i db_id ( database_id db )
    : ( Vec u ) value ( bytes_from_str `x` )
    : ~ i k 0
    ~ < k ( page_v2_limited_production_max_records ) {
        : ( Vec u ) key ( ndb_bind_int k )
        : !v NurlDbErr put_r ( page_catalog_put . st page_catalog db_id key value )
        ( vec_free [u] key )
        ?? put_r {
            F e → {
                ( nurl_print `seed-limit ` )
                ( nurl_print ( nurl_str_int k ) )
                ( nurl_print ` ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                ( vec_free [u] value )
                ^ 1
            }
            T _ → {}
        }
        = k + k 1
    }
    ( vec_free [u] value )
    ^ 0
}

@ main → i {
    : s prod_dir `nurl_db_page_production_bounds_test`
    : s experimental_dir `nurl_db_page_production_bounds_experimental_test`
    ( cleanup_page_production_bounds_dir prod_dir )
    ( cleanup_page_production_bounds_dir experimental_dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default prod_dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : ( Vec u ) too_big_key ( bounds_bytes + ( page_v2_limited_production_max_key_bytes ) 1 # u 75 )
                    : ( Vec u ) small_value ( bytes_from_str `v` )
                    : !v NurlDbErr key_r ( database_put db too_big_key small_value )
                    ? != ( expect_bounds_v `too-big-key` key_r F ) 0 { = exit_code 3 } {}
                    ( vec_free [u] too_big_key )

                    : ( Vec u ) small_key ( bytes_from_str `small` )
                    : ( Vec u ) too_big_value ( bounds_bytes + ( page_v2_limited_production_max_value_bytes ) 1 # u 86 )
                    : !v NurlDbErr value_r ( database_put db small_key too_big_value )
                    ? != ( expect_bounds_v `too-big-value` value_r F ) 0 { = exit_code 4 } {}
                    ( vec_free [u] too_big_value )

                    ? == exit_code 0 {
                        ? != ( seed_catalog_to_profile_limit env db ) 0 { = exit_code 5 } {}
                    } {}

                    ? == exit_code 0 {
                        : ( Vec u ) new_key ( ndb_bind_int ( page_v2_limited_production_max_records ) )
                        : !v NurlDbErr over_count ( database_put db new_key small_value )
                        ? != ( expect_bounds_v `too-many-records` over_count F ) 0 { = exit_code 6 } {}
                        ( vec_free [u] new_key )
                    } {}

                    ? == exit_code 0 {
                        : ( Vec u ) existing_key ( ndb_bind_int 42 )
                        : !v NurlDbErr update_existing ( database_put db existing_key small_value )
                        ? != ( expect_bounds_v `update-at-limit` update_existing T ) 0 { = exit_code 7 } {}
                        ( vec_free [u] existing_key )
                    } {}

                    ? == exit_code 0 {
                        : !Transaction NurlDbErr tx_r ( transaction_begin env )
                        ?? tx_r {
                            F e → {
                                ( nurl_print `tx-begin ` )
                                ( nurl_print ( ndb_err_msg e ) )
                                ( nurl_print `\n` )
                                = exit_code 8
                            }
                            T tx → {
                                : ( Vec u ) delete_key ( ndb_bind_int 0 )
                                : !v NurlDbErr del_r ( transaction_delete tx db delete_key )
                                ? != ( expect_bounds_v `delete-at-limit` del_r T ) 0 { = exit_code 9 } {}
                                ( vec_free [u] delete_key )
                                : ( Vec u ) insert_key ( ndb_bind_int + ( page_v2_limited_production_max_records ) 1 )
                                : !v NurlDbErr insert_r ( transaction_put tx db insert_key small_value )
                                ? != ( expect_bounds_v `insert-after-delete-at-limit` insert_r T ) 0 { = exit_code 10 } {}
                                ( vec_free [u] insert_key )
                                : !v NurlDbErr abort_r ( transaction_abort tx )
                                ?? abort_r {
                                    T _ → {}
                                    F e → {
                                        ( nurl_print `abort ` )
                                        ( nurl_print ( ndb_err_msg e ) )
                                        ( nurl_print `\n` )
                                        ? == exit_code 0 { = exit_code 11 } {}
                                    }
                                }
                                ( transaction_free tx )
                            }
                        }
                    } {}

                    ( vec_free [u] small_key )
                    ( vec_free [u] small_value )
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed {
                T _ → {}
                F e → {
                    ( nurl_print `close ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ? == exit_code 0 { = exit_code 12 } {}
                }
            }
        }
    }

    ? == exit_code 0 {
        : EnvConfig exp_cfg ( env_config_default experimental_dir )
        = . exp_cfg engine @ StorageEngine { PageV2 }
        = . exp_cfg durability @ DurabilityPolicy { Sync }
        = . exp_cfg production F
        : !Environment NurlDbErr exp_open ( env_open exp_cfg )
        ?? exp_open {
            F e → {
                ( nurl_print `experimental-open ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 13
            }
            T exp_env → {
                : !Database NurlDbErr exp_db_r ( env_open_database exp_env `main` )
                ?? exp_db_r {
                    F e → {
                        ( nurl_print `experimental-db ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 14
                    }
                    T exp_db → {
                        : ( Vec u ) long_value ( bounds_bytes + ( page_v2_limited_production_max_value_bytes ) 1 # u 69 )
                        : !v NurlDbErr exp_put ( database_put_str exp_db `outside-profile` `still-ok` )
                        ? != ( expect_bounds_v `experimental-normal-put` exp_put T ) 0 { = exit_code 15 } {}
                        : ( Vec u ) exp_key ( bytes_from_str `long-value` )
                        : !v NurlDbErr exp_long ( database_put exp_db exp_key long_value )
                        ? != ( expect_bounds_v `experimental-long-value` exp_long T ) 0 { = exit_code 16 } {}
                        ( vec_free [u] exp_key )
                        ( vec_free [u] long_value )
                        ( database_free exp_db )
                    }
                }
                : !v NurlDbErr exp_close ( env_close exp_env )
                ?? exp_close {
                    T _ → {}
                    F e → {
                        ( nurl_print `experimental-close ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ? == exit_code 0 { = exit_code 17 } {}
                    }
                }
            }
        }
        ( env_config_free exp_cfg )
    } {}

    ( env_config_free cfg )
    ( cleanup_page_production_bounds_dir prod_dir )
    ( cleanup_page_production_bounds_dir experimental_dir )
    ^ exit_code
}
