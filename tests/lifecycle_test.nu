$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_lifecycle_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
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

@ print_close_result s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s db_dir `nurl_db_lifecycle_db_test`
    : s tx_dir `nurl_db_lifecycle_tx_test`
    : s cursor_dir `nurl_db_lifecycle_cursor_test`
    ( cleanup_lifecycle_dir db_dir )
    ( cleanup_lifecycle_dir tx_dir )
    ( cleanup_lifecycle_dir cursor_dir )
    : ~ i exit_code 0

    : EnvConfig db_cfg ( env_config_default db_dir )
    = . db_cfg durability @ DurabilityPolicy { NoSync }
    : !Environment NurlDbErr db_open ( env_open db_cfg )
    ?? db_open {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr close_live_db ( env_close env )
                    ( print_close_result `close-with-db` close_live_db )
                    ?? close_live_db {
                        T _ → { = exit_code 10 }
                        F e → {
                            ?? e {
                                DbHandleOpen → {}
                                _ → = exit_code 11
                            }
                        }
                    }
                    ? == exit_code 0 {
                        ( database_free db )
                        : !v NurlDbErr close_after_db ( env_close env )
                        ( print_close_result `close-after-db-free` close_after_db )
                        ?? close_after_db { T _ → {} F _ → = exit_code 12 }
                    } {}
                }
                F e → {
                    ( nurl_print `db case open err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 13
                }
            }
        }
        F e → {
            ( nurl_print `db case env err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 14
        }
    }

    ? == exit_code 0 {
        : EnvConfig tx_cfg ( env_config_default tx_dir )
        = . tx_cfg durability @ DurabilityPolicy { NoSync }
        : !Environment NurlDbErr tx_open ( env_open tx_cfg )
        ?? tx_open {
            T env → {
                : !Database NurlDbErr db_r ( env_open_database env `main` )
                ?? db_r {
                    T db → {
                        : !Transaction NurlDbErr tx_r ( transaction_begin env )
                        ?? tx_r {
                            T tx → {
                                : !v NurlDbErr close_live_tx ( env_close env )
                                ( print_close_result `close-with-tx` close_live_tx )
                                ?? close_live_tx {
                                    T _ → { = exit_code 20 }
                                    F e → {
                                        ?? e {
                                            DbHandleOpen → {}
                                            _ → = exit_code 21
                                        }
                                    }
                                }
                                ? == exit_code 0 {
                                    : !v NurlDbErr abort_r ( transaction_abort tx )
                                    ?? abort_r { T _ → {} F _ → = exit_code 22 }
                                    ( transaction_free tx )
                                    ( database_free db )
                                    : !v NurlDbErr close_after_tx ( env_close env )
                                    ( print_close_result `close-after-tx-free` close_after_tx )
                                    ?? close_after_tx { T _ → {} F _ → = exit_code 23 }
                                } {}
                            }
                            F e → {
                                ( nurl_print `tx begin err ` )
                                ( nurl_print ( ndb_err_msg e ) )
                                ( nurl_print `\n` )
                                = exit_code 24
                            }
                        }
                    }
                    F e → {
                        ( nurl_print `tx db err ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 25
                    }
                }
            }
            F e → {
                ( nurl_print `tx env err ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 26
            }
        }
        ( env_config_free tx_cfg )
    } {}

    ? == exit_code 0 {
        : EnvConfig cursor_cfg ( env_config_default cursor_dir )
        = . cursor_cfg durability @ DurabilityPolicy { NoSync }
        : !Environment NurlDbErr cursor_open_r ( env_open cursor_cfg )
        ?? cursor_open_r {
            T env → {
                : !Database NurlDbErr db_r ( env_open_database env `main` )
                ?? db_r {
                    T db → {
                        : Cursor cur ( cursor_open db )
                        : !v NurlDbErr close_live_cursor ( env_close env )
                        ( print_close_result `close-with-cursor` close_live_cursor )
                        ?? close_live_cursor {
                            T _ → { = exit_code 30 }
                            F e → {
                                ?? e {
                                    DbHandleOpen → {}
                                    _ → = exit_code 31
                                }
                            }
                        }
                        ? == exit_code 0 {
                            ( cursor_free cur )
                            ( database_free db )
                            : !v NurlDbErr close_after_cursor ( env_close env )
                            ( print_close_result `close-after-cursor-free` close_after_cursor )
                            ?? close_after_cursor { T _ → {} F _ → = exit_code 32 }
                        } {}
                    }
                    F e → {
                        ( nurl_print `cursor db err ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        = exit_code 33
                    }
                }
            }
            F e → {
                ( nurl_print `cursor env err ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 34
            }
        }
        ( env_config_free cursor_cfg )
    } {}

    ( env_config_free db_cfg )
    ( cleanup_lifecycle_dir db_dir )
    ( cleanup_lifecycle_dir tx_dir )
    ( cleanup_lifecycle_dir cursor_dir )
    ^ exit_code
}
