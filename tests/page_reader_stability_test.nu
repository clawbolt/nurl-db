$ `nurl-db/src/db.nu`
$ `nurl-db/tests/test_env.nu`
$ `nurl-db/tests/test_model.nu`

@ print_page_reader_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ print_page_reader_get Database db s key s label → v {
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
    : s dir `nurl_db_page_reader_stability_test`
    ( test_env_cleanup_home dir )
    : EnvConfig cfg ( test_env_page_v2_sync_config dir )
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
            ?? db_r {
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 2
                }
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `a` `one` )
                    : !v NurlDbErr p2 ( database_put_str db `b` `two` )
                    ( print_page_reader_v `seed-a` p1 )
                    ( print_page_reader_v `seed-b` p2 )

                    : Cursor cur ( cursor_open db )
                    : i snapshot_count ( test_model_cursor_count cur )
                    ( nurl_print `cursor-count-before-write ` )
                    ( nurl_print ( nurl_str_int snapshot_count ) )
                    ( nurl_print `\n` )
                    ? != snapshot_count 2 { = exit_code 10 } {}

                    : !v NurlDbErr blocked_put ( database_put_str db `c` `three` )
                    ( print_page_reader_v `put-with-live-cursor` blocked_put )
                    ?? blocked_put {
                        T _ → = exit_code 11
                        F e → ?? e { DbLockConflict → {} _ → = exit_code 12 }
                    }

                    ( print_page_reader_get db `c` `c-before-cursor-free` )
                    : ?String c_before ( database_get_str db `c` )
                    ?? c_before {
                        T value → { ( string_free value ) = exit_code 13 }
                        F empty → ( string_free empty )
                    }

                    : i snapshot_count_after ( test_model_cursor_count cur )
                    ( nurl_print `cursor-count-after-blocked-write ` )
                    ( nurl_print ( nurl_str_int snapshot_count_after ) )
                    ( nurl_print `\n` )
                    ? != snapshot_count_after 2 { = exit_code 14 } {}

                    ( cursor_free cur )

                    : !v NurlDbErr after_free_put ( database_put_str db `c` `three` )
                    ( print_page_reader_v `put-after-cursor-free` after_free_put )
                    ?? after_free_put { F _ → = exit_code 15 T _ → {} }
                    ( print_page_reader_get db `c` `c-after-cursor-free` )
                    : ?String c_after ( database_get_str db `c` )
                    ?? c_after {
                        T value → {
                            ? != ( nurl_str_eq ( string_data value ) `three` ) 1 { = exit_code 16 } {}
                            ( string_free value )
                        }
                        F empty → { ( string_free empty ) = exit_code 17 }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 20 } {} } }
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_page_reader_get db2 `c` `c-after-reopen` )
                    : ?String c_reopen ( database_get_str db2 `c` )
                    ?? c_reopen {
                        T value → {
                            ? != ( nurl_str_eq ( string_data value ) `three` ) 1 { = exit_code 21 } {}
                            ( string_free value )
                        }
                        F empty → { ( string_free empty ) = exit_code 22 }
                    }
                    ( database_free db2 )
                }
                F e → { ( nurl_print `db2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 23 } {} }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F e → { ( nurl_print `close2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 24 } {} } }
        }
        F e → { ( nurl_print `reopen ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 25 } {} }
    }

    ( env_config_free cfg )
    ( test_env_cleanup_home dir )
    ^ exit_code
}
