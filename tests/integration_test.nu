$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_integration_dir s dir → v {
    : ~ i k 0
    ~ < k 64 {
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

@ print_str Database db s key s label → v {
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

@ print_int Database db i key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?i got ( database_get_int db key )
    ?? got {
        T value → ( nurl_print ( nurl_str_int value ) )
        F _ → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ count_cursor Database db → i {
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

@ print_file_count s dir s label → v {
    : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids dir )
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? ids_r {
        T ids → {
            ( nurl_print ( nurl_str_int ( vec_len [i] ids ) ) )
            ( vec_free [i] ids )
        }
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_integration_test`
    ( cleanup_integration_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg log_file_max 128
    = . cfg durability @ DurabilityPolicy { NoSync }

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : !v NurlDbErr put_r ( transaction_put_str tx db `alpha` `one` )
                            ?? put_r { T _ → {} F _ → {} }
                            : !v NurlDbErr commit_r ( transaction_commit tx )
                            ?? commit_r { T _ → ( nurl_print `commit ok\n` ) F e → { ( nurl_print `commit ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
                            ( transaction_free tx )
                        }
                        F e → {
                            ( nurl_print `begin ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }
                    : !v NurlDbErr pi ( database_put_int db 2 200 )
                    ?? pi { T _ → {} F _ → {} }
                    ( database_free db )
                }
                F e → {
                    ( nurl_print `db ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_str db2 `alpha` `reopen-alpha` )
                    ( print_int db2 2 `reopen-int` )
                    ( nurl_print `scan-count ` )
                    ( nurl_print ( nurl_str_int ( count_cursor db2 ) ) )
                    ( nurl_print `\n` )
                    : !CleanerStats NurlDbErr clean_r ( env_clean env2 )
                    ?? clean_r {
                        T stats → {
                            ( nurl_print `clean-removed ` )
                            ( nurl_print ( nurl_str_int . stats files_removed ) )
                            ( nurl_print `\n` )
                        }
                        F e → {
                            ( nurl_print `clean ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }
                    ( database_free db2 )
                }
                F e → {
                    ( nurl_print `db2 ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
        F e → {
            ( nurl_print `reopen ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }
    ( print_file_count dir `files-after-clean` )

    : !Environment NurlDbErr final_open ( env_open cfg )
    ?? final_open {
        T env3 → {
            : !Database NurlDbErr db3_r ( env_open_database env3 `main` )
            ?? db3_r {
                T db3 → {
                    ( print_str db3 `alpha` `final-alpha` )
                    ( print_int db3 2 `final-int` )
                    ( database_free db3 )
                }
                F e → {
                    ( nurl_print `db3 ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed3 ( env_close env3 )
            ?? closed3 { T _ → {} F _ → {} }
        }
        F e → {
            ( nurl_print `final-open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }

    ( env_config_free cfg )
    ( cleanup_integration_dir dir )
    ^ 0
}
