$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_engine_diff_dir s dir → v {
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

@ engine_diff_apply s dir StorageEngine engine → v {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine engine
    = . cfg durability @ DurabilityPolicy { NoSync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr a ( database_put_str db `a` `one` )
                    : !v NurlDbErr b ( database_put_str db `b` `two` )
                    ?? a { T _ → {} F _ → {} }
                    ?? b { T _ → {} F _ → {} }
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr p ( transaction_put_str tx db `c` `three` )
                            ?? p { T _ → {} F _ → {} }
                            : !v NurlDbErr c ( transaction_commit tx )
                            ?? c { T _ → {} F _ → {} }
                            ( transaction_free tx )
                        }
                        F _ → {}
                    }
                    : !Transaction NurlDbErr abort_r ( transaction_begin env )
                    ?? abort_r {
                        T tx2 → {
                            : !v NurlDbErr p2 ( transaction_put_str tx2 db `d` `four` )
                            ?? p2 { T _ → {} F _ → {} }
                            : !v NurlDbErr ab ( transaction_abort tx2 )
                            ?? ab { T _ → {} F _ → {} }
                            ( transaction_free tx2 )
                        }
                        F _ → {}
                    }
                    : !b NurlDbErr del ( database_delete_str db `a` )
                    ?? del { T _ → {} F _ → {} }
                    ( database_free db )
                }
                F _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    ( env_config_free cfg )
}

@ engine_diff_count s dir StorageEngine engine → i {
    : ~ i out 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine engine
    = . cfg durability @ DurabilityPolicy { NoSync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    = out ( database_count db )
                    ( database_free db )
                }
                F _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    ( env_config_free cfg )
    ^ out
}

@ engine_diff_has_str s dir StorageEngine engine s key s expected → b {
    : ~ b ok F
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine engine
    = . cfg durability @ DurabilityPolicy { NoSync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : ?String got ( database_get_str db key )
                    ?? got {
                        T value → {
                            ? == ( nurl_str_eq ( string_data value ) expected ) 1 {
                                = ok T
                            } {}
                            ( string_free value )
                        }
                        F empty → ( string_free empty )
                    }
                    ( database_free db )
                }
                F _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    ( env_config_free cfg )
    ^ ok
}

@ engine_diff_missing s dir StorageEngine engine s key → b {
    : ~ b ok F
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine engine
    = . cfg durability @ DurabilityPolicy { NoSync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : ?String got ( database_get_str db key )
                    ?? got {
                        T value → ( string_free value )
                        F empty → {
                            ( string_free empty )
                            = ok T
                        }
                    }
                    ( database_free db )
                }
                F _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    ( env_config_free cfg )
    ^ ok
}

@ print_bool s label b value → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ? value { ( nurl_print `T` ) } { ( nurl_print `F` ) }
    ( nurl_print `\n` )
}

@ main → i {
    : s legacy_dir `nurl_db_engine_diff_legacy`
    : s page_dir `nurl_db_engine_diff_page`
    ( cleanup_engine_diff_dir legacy_dir )
    ( cleanup_engine_diff_dir page_dir )
    ( engine_diff_apply legacy_dir @ StorageEngine { Legacy } )
    ( engine_diff_apply page_dir @ StorageEngine { PageV2 } )
    : i legacy_count ( engine_diff_count legacy_dir @ StorageEngine { Legacy } )
    : i page_count ( engine_diff_count page_dir @ StorageEngine { PageV2 } )
    ( nurl_print `legacy-count ` )
    ( nurl_print ( nurl_str_int legacy_count ) )
    ( nurl_print ` page-count ` )
    ( nurl_print ( nurl_str_int page_count ) )
    ( nurl_print `\n` )
    : ~ b count_match F
    ? == legacy_count page_count { = count_match T } {}
    : b legacy_b ( engine_diff_has_str legacy_dir @ StorageEngine { Legacy } `b` `two` )
    : b page_b ( engine_diff_has_str page_dir @ StorageEngine { PageV2 } `b` `two` )
    : b legacy_c ( engine_diff_has_str legacy_dir @ StorageEngine { Legacy } `c` `three` )
    : b page_c ( engine_diff_has_str page_dir @ StorageEngine { PageV2 } `c` `three` )
    : b legacy_a_missing ( engine_diff_missing legacy_dir @ StorageEngine { Legacy } `a` )
    : b page_a_missing ( engine_diff_missing page_dir @ StorageEngine { PageV2 } `a` )
    : b legacy_d_missing ( engine_diff_missing legacy_dir @ StorageEngine { Legacy } `d` )
    : b page_d_missing ( engine_diff_missing page_dir @ StorageEngine { PageV2 } `d` )
    : ~ b b_match F
    : ~ b c_match F
    : ~ b a_missing_match F
    : ~ b d_missing_match F
    ? & legacy_b page_b { = b_match T } {}
    ? & legacy_c page_c { = c_match T } {}
    ? & legacy_a_missing page_a_missing { = a_missing_match T } {}
    ? & legacy_d_missing page_d_missing { = d_missing_match T } {}
    ( print_bool `count-match` count_match )
    ( print_bool `b-match` b_match )
    ( print_bool `c-match` c_match )
    ( print_bool `a-missing` a_missing_match )
    ( print_bool `d-missing` d_missing_match )
    ( cleanup_engine_diff_dir legacy_dir )
    ( cleanup_engine_diff_dir page_dir )
    ^ 0
}
