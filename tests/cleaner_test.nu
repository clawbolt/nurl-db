$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_cleaner_dir s dir → v {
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

@ print_hex_or_none Database db ( Vec u ) key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( database_get db key )
    ?? got {
        T value → {
            : String hx ( bytes_to_hex value )
            ( nurl_print ( string_data hx ) )
            ( string_free hx )
            ( vec_free [u] value )
        }
        F empty → {
            ( vec_free [u] empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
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

@ append_tail_to_latest s dir → v {
    : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids dir )
    ?? ids_r {
        T ids → {
            : i n ( vec_len [i] ids )
            ? > n 0 {
                : ?i last_opt ( vec_get [i] ids - n 1 )
                ?? last_opt {
                    T last_id → {
                        : String path ( log_file_path dir last_id )
                        : ( Vec u ) tail ( bytes_from_str `tail` )
                        : !v IoErr wr ( append_file_bytes ( string_data path ) tail )
                        ?? wr { T _ → {} F _ → {} }
                        ( vec_free [u] tail )
                        ( string_free path )
                    }
                    F _ → {}
                }
            } {}
            ( vec_free [i] ids )
        }
        F _ → {}
    }
}

@ print_utilization s dir → v {
    : !( Vec CleanerFileUtilization ) NurlDbErr util_r ( cleaner_file_utilization_home dir )
    ?? util_r {
        T util → {
            : ~ i obsolete 0
            : ~ i live 0
            : i n ( vec_len [CleanerFileUtilization] util )
            : ~ i k 0
            ~ < k n {
                : ?CleanerFileUtilization got ( vec_get [CleanerFileUtilization] util k )
                ?? got {
                    T u → {
                        = obsolete + obsolete . u obsolete_bytes
                        = live + live . u live_bytes
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( nurl_print `util files ` )
            ( nurl_print ( nurl_str_int n ) )
            ( nurl_print ` live ` )
            ( nurl_print ( nurl_str_int live ) )
            ( nurl_print ` obsolete ` )
            ( nurl_print ( nurl_str_int obsolete ) )
            ( nurl_print `\n` )
            ( vec_free [CleanerFileUtilization] util )
        }
        F e → {
            ( nurl_print `util err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }
}

@ print_cleaner_stats CleanerStats stats s label → v {
    ( nurl_print label )
    ( nurl_print ` files ` )
    ( nurl_print ( nurl_str_int . stats files_before ) )
    ( nurl_print `->` )
    ( nurl_print ( nurl_str_int . stats files_after ) )
    ( nurl_print ` removed ` )
    ( nurl_print ( nurl_str_int . stats files_removed ) )
    ( nurl_print ` bytes ` )
    ( nurl_print ( nurl_str_int . stats bytes_removed ) )
    ( nurl_print ` checkpoint ` )
    ( nurl_print ( nurl_str_int . stats checkpoint_lsn ) )
    ( nurl_print `\n` )
}

@ put_value Database db ( Vec u ) key s text → v {
    : ( Vec u ) value ( bytes_from_str text )
    : !v NurlDbErr put_r ( database_put db key value )
    ?? put_r {
        T _ → {}
        F e → {
            ( nurl_print `put err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }
    ( vec_free [u] value )
}

@ main → i {
    : s dir `nurl_db_cleaner_test`
    : s empty_dir `nurl_db_cleaner_empty_test`
    ( cleanup_cleaner_dir dir )
    ( cleanup_cleaner_dir empty_dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg log_file_max 128
    = . cfg durability @ DurabilityPolicy { NoSync }
    : EnvConfig empty_cfg ( env_config_default empty_dir )
    = . empty_cfg log_file_max 128
    = . empty_cfg durability @ DurabilityPolicy { NoSync }

    : !Environment NurlDbErr empty_open ( env_open empty_cfg )
    ?? empty_open {
        T empty_env → {
            : !CleanerStats NurlDbErr empty_clean ( env_clean empty_env )
            ?? empty_clean {
                T stats → ( print_cleaner_stats stats `clean-empty` )
                F e → {
                    ( nurl_print `clean-empty err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr empty_close ( env_close empty_env )
            ?? empty_close { T _ → {} F _ → {} }
        }
        F e → {
            ( nurl_print `empty-open err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }

    : ( Vec u ) key ( bytes_from_str `key` )
    : ( Vec u ) temp_key ( bytes_from_str `temp` )

    : !CleanerStats NurlDbErr no_cp ( cleaner_retire_before_checkpoint_lsn dir 0 )
    ?? no_cp {
        T stats → ( print_cleaner_stats stats `retire-no-checkpoint unexpected` )
        F e → {
            ( nurl_print `retire-no-checkpoint ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print `db err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
                T db → {
                    ( put_value db key `value-00` )
                    ( put_value db key `value-01` )
                    ( put_value db key `value-02` )
                    ( put_value db key `value-03` )
                    ( put_value db key `value-04` )
                    ( put_value db key `value-05` )
                    ( put_value db key `value-06` )
                    ( put_value db key `value-07` )
                    ( print_file_count dir `files-before` )
                    ( print_utilization dir )

                    : !Transaction NurlDbErr tx_r ( transaction_begin env )
                    ?? tx_r {
                        T tx → {
                            : ( Vec u ) temp_value ( bytes_from_str `pending` )
                            : !v NurlDbErr tp ( transaction_put tx db temp_key temp_value )
                            ?? tp { T _ → {} F _ → {} }
                            ( vec_free [u] temp_value )
                            : !CleanerStats NurlDbErr locked ( env_clean env )
                            ?? locked {
                                T stats → ( print_cleaner_stats stats `clean-with-lock unexpected` )
                                F e → {
                                    ( nurl_print `clean-with-lock ` )
                                    ( nurl_print ( ndb_err_msg e ) )
                                    ( nurl_print `\n` )
                                }
                            }
                            : !v NurlDbErr ar ( transaction_abort tx )
                            ?? ar { T _ → {} F _ → {} }
                            ( transaction_free tx )
                        }
                        F e → {
                            ( nurl_print `tx err ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }

                    : !i NurlDbErr cp_r ( env_checkpoint env )
                    ?? cp_r {
                        T lsn → {
                            ( nurl_print `manual-checkpoint ` )
                            ( nurl_print ( nurl_str_int lsn ) )
                            ( nurl_print `\n` )
                        }
                        F e → {
                            ( nurl_print `manual-checkpoint err ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }
                    ( print_utilization dir )
                    ( database_free db )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }

    : !Environment NurlDbErr reopened ( env_open cfg )
    ?? reopened {
        F e → {
            ( nurl_print `reopen err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env2 → {
            : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
            ?? db2_r {
                T db2 → {
                    ( print_hex_or_none db2 key `after-checkpoint` )
                    : !CleanerStats NurlDbErr clean_r ( env_clean env2 )
                    ?? clean_r {
                        T stats → ( print_cleaner_stats stats `clean` )
                        F e → {
                            ( nurl_print `clean err ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }
                    ( print_hex_or_none db2 key `after-clean-open` )
                    ( database_free db2 )
                }
                F e → {
                    ( nurl_print `db2 err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed2 ( env_close env2 )
            ?? closed2 { T _ → {} F _ → {} }
        }
    }
    ( print_file_count dir `files-after-clean` )

    : !Environment NurlDbErr final_open ( env_open cfg )
    ?? final_open {
        F e → {
            ( nurl_print `final-open err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env3 → {
            : !Database NurlDbErr db3_r ( env_open_database env3 `main` )
            ?? db3_r {
                T db3 → {
                    ( print_hex_or_none db3 key `after-reopen-clean` )
                    ( database_free db3 )
                }
                F e → {
                    ( nurl_print `db3 err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed3 ( env_close env3 )
            ?? closed3 { T _ → {} F _ → {} }
        }
    }

    ( append_tail_to_latest dir )
    : !Environment NurlDbErr tail_open ( env_open cfg )
    ?? tail_open {
        F e → {
            ( nurl_print `tail-open err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env4 → {
            : !Database NurlDbErr db4_r ( env_open_database env4 `main` )
            ?? db4_r {
                T db4 → {
                    : !CleanerStats NurlDbErr tail_clean ( env_clean env4 )
                    ?? tail_clean {
                        T stats → ( print_cleaner_stats stats `clean-after-tail` )
                        F e → {
                            ( nurl_print `clean-after-tail err ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }
                    ( print_hex_or_none db4 key `after-tail-clean` )
                    ( database_free db4 )
                }
                F e → {
                    ( nurl_print `db4 err ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed4 ( env_close env4 )
            ?? closed4 { T _ → {} F _ → {} }
        }
    }

    ( vec_free [u] key )
    ( vec_free [u] temp_key )
    ( env_config_free cfg )
    ( env_config_free empty_cfg )
    ( cleanup_cleaner_dir dir )
    ( cleanup_cleaner_dir empty_dir )
    ^ 0
}
