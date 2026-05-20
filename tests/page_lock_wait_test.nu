$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_lock_wait_dir s dir → v {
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

@ print_lock_wait_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ print_lock_wait_get Database db s key s label → v {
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

@ expect_lock_wait_get Database db s key s expected i code → i {
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ? != ( nurl_str_eq ( string_data value ) expected ) 1 { ( string_free value ) ^ code } {}
            ( string_free value )
            ^ 0
        }
        F empty → {
            ( string_free empty )
            ^ code
        }
    }
    ^ code
}

@ main → i {
    : s dir `nurl_db_page_lock_wait_test`
    ( cleanup_page_lock_wait_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : ~ i exit_code 0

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
            : !Database NurlDbErr aux_r ( env_open_database env `aux` )
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    ?? aux_r {
                        F e → {
                            ( nurl_print `aux ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                            = exit_code 3
                        }
                        T aux → {
                            : !Transaction NurlDbErr txa_r ( transaction_begin env )
                            : !Transaction NurlDbErr txb_r ( transaction_begin env )
                            ?? txa_r {
                                F e → {
                                    ( nurl_print `txa ` )
                                    ( nurl_print ( ndb_err_msg e ) )
                                    ( nurl_print `\n` )
                                    = exit_code 4
                                }
                                T txa → {
                                    ?? txb_r {
                                        F e → {
                                            ( nurl_print `txb ` )
                                            ( nurl_print ( ndb_err_msg e ) )
                                            ( nurl_print `\n` )
                                            = exit_code 5
                                        }
                                        T txb → {
                                            : !v NurlDbErr a_same ( transaction_put_str txa db `same` `a` )
                                            ( print_lock_wait_v `txa-lock-same` a_same )
                                            ?? a_same { F _ → = exit_code 6 T _ → {} }

                                            : !v NurlDbErr b_same_conflict ( transaction_put_str txb db `same` `b` )
                                            ( print_lock_wait_v `txb-same-no-wait` b_same_conflict )
                                            ?? b_same_conflict {
                                                T _ → = exit_code 7
                                                F e → ?? e { DbLockConflict → {} _ → = exit_code 8 }
                                            }
                                            ( nurl_print `txb-active-after-conflict ` )
                                            ( nurl_print ? ( transaction_active txb ) `T` `F` )
                                            ( nurl_print `\n` )
                                            ? ! ( transaction_active txb ) { = exit_code 9 } {}

                                            : !v NurlDbErr b_other ( transaction_put_str txb db `other` `other-main` )
                                            : !v NurlDbErr b_aux_same ( transaction_put_str txb aux `same` `other-db` )
                                            ( print_lock_wait_v `txb-other-key` b_other )
                                            ( print_lock_wait_v `txb-same-other-db` b_aux_same )
                                            ?? b_other { F _ → = exit_code 10 T _ → {} }
                                            ?? b_aux_same { F _ → = exit_code 11 T _ → {} }

                                            : !v NurlDbErr ca ( transaction_commit txa )
                                            ( print_lock_wait_v `txa-commit` ca )
                                            ?? ca { F _ → = exit_code 12 T _ → {} }

                                            : !v NurlDbErr b_same_after ( transaction_put_str txb db `same` `b` )
                                            ( print_lock_wait_v `txb-same-after-release` b_same_after )
                                            ?? b_same_after { F _ → = exit_code 13 T _ → {} }
                                            : !v NurlDbErr cb ( transaction_commit txb )
                                            ( print_lock_wait_v `txb-commit` cb )
                                            ?? cb { F _ → = exit_code 14 T _ → {} }
                                            ( transaction_free txb )
                                        }
                                    }
                                    ( transaction_free txa )
                                }
                            }

                            ( print_lock_wait_get db `same` `main-same` )
                            ( print_lock_wait_get db `other` `main-other` )
                            ( print_lock_wait_get aux `same` `aux-same` )
                            : i chk_same ( expect_lock_wait_get db `same` `b` 15 )
                            : i chk_other ( expect_lock_wait_get db `other` `other-main` 16 )
                            : i chk_aux ( expect_lock_wait_get aux `same` `other-db` 17 )
                            ? != chk_same 0 { = exit_code chk_same } {}
                            ? != chk_other 0 { = exit_code chk_other } {}
                            ? != chk_aux 0 { = exit_code chk_aux } {}
                            ( database_free aux )
                        }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 20 } {} } }
        }
    }

    ( env_config_free cfg )
    ( cleanup_page_lock_wait_dir dir )
    ^ exit_code
}
