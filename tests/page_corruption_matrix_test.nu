$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`

@ cleanup_corruption_matrix_dir s dir → v {
    : ~ i k 0
    ~ < k 32 {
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
    : String manifest ( manifest_file_path dir )
    ? ( file_exists ( string_data manifest ) ) {
        : !v IoErr _ ( file_delete ( string_data manifest ) )
    } {}
    ( string_free manifest )
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) {
        : !v IoErr _ ( dir_remove ( string_data lock_path ) )
    } {}
    ( string_free lock_path )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ corruption_write_basic_env s dir b production → !v NurlDbErr {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production production
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( env_config_free cfg )
            ^ @ !v NurlDbErr { F e }
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    : !v NurlDbErr _ ( env_close env )
                    ( env_config_free cfg )
                    ^ @ !v NurlDbErr { F e }
                }
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `key` `value` )
                    ( database_free db )
                    ?? put_r {
                        F e → {
                            : !v NurlDbErr _ ( env_close env )
                            ( env_config_free cfg )
                            ^ @ !v NurlDbErr { F e }
                        }
                        T _ → {}
                    }
                }
            }
            : !i NurlDbErr cp_r ( env_checkpoint env )
            ?? cp_r {
                F e → {
                    : !v NurlDbErr _ ( env_close env )
                    ( env_config_free cfg )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ( env_config_free cfg )
            ?? close_r {
                T _ → ^ @ !v NurlDbErr { T 0 }
                F e → ^ @ !v NurlDbErr { F e }
            }
        }
    }
}

@ corruption_append_tail s dir → v {
    : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids dir )
    ?? ids_r {
        T ids → {
            : i n ( vec_len [i] ids )
            ? > n 0 {
                : ?i last_opt ( vec_get [i] ids - n 1 )
                ?? last_opt {
                    T file_id → {
                        : String path ( log_file_path dir file_id )
                        : ( Vec u ) tail ( bytes_from_str `tail` )
                        : !v IoErr _ ( append_file_bytes ( string_data path ) tail )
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

@ corruption_flip_log_byte s dir → v {
    : String path ( log_file_path dir 0 )
    : !( Vec u ) IoErr read_r ( read_file_bytes ( string_data path ) )
    ?? read_r {
        T bytes → {
            ? > ( vec_len [u] bytes ) 39 {
                ( vec_set [u] bytes 39 # u 123 )
                : !v IoErr _ ( write_file_bytes ( string_data path ) bytes )
            } {}
            ( vec_free [u] bytes )
        }
        F _ → {}
    }
    ( string_free path )
}

@ corruption_root_page_id s dir → i {
    : ~ i root_id 0
    : !LogScanResult NurlDbErr scan_r ( log_scan_home dir )
    ?? scan_r {
        T scan → {
            : !PageCatalog NurlDbErr recovered_r ( page_recover_scan_with_home scan 4096 dir T )
            ?? recovered_r {
                T catalog → {
                    : ?PageBtree tree_opt ( page_catalog_tree catalog 1 )
                    ?? tree_opt { T tree → = root_id ( page_btree_root_page_id tree ) F _ → {} }
                    ( page_catalog_free catalog )
                }
                F _ → {}
            }
            ( log_scan_result_free scan )
        }
        F _ → {}
    }
    ^ root_id
}

@ corruption_flip_root_page_magic s dir → v {
    : i root_id ( corruption_root_page_id dir )
    : String path ( page_file_path dir )
    : !( Vec u ) IoErr read_r ( read_file_bytes ( string_data path ) )
    ?? read_r {
        T bytes → {
            : i off * root_id 4096
            ? > ( vec_len [u] bytes ) off {
                ( vec_set [u] bytes off # u 88 )
                : !v IoErr _ ( write_file_bytes ( string_data path ) bytes )
            } {}
            ( vec_free [u] bytes )
        }
        F _ → {}
    }
    ( string_free path )
}

@ corruption_reopen_value s dir s label → i {
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print label )
            ( nurl_print ` ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = failures + failures 1
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → {
                    ( nurl_print label )
                    ( nurl_print ` ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = failures + failures 1
                }
                T db → {
                    : ?String got ( database_get_str db `key` )
                    ?? got {
                        T value → {
                            ( nurl_print label )
                            ( nurl_print ` ` )
                            ( nurl_print ( string_data value ) )
                            ( nurl_print `\n` )
                            ? != ( nurl_str_eq ( string_data value ) `value` ) 1 { = failures + failures 1 } {}
                            ( string_free value )
                        }
                        F empty → {
                            ( string_free empty )
                            ( nurl_print label )
                            ( nurl_print ` none\n` )
                            = failures + failures 1
                        }
                    }
                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
        }
    }
    ( env_config_free cfg )
    ^ failures
}

@ corruption_expect_open_failure s dir s label → i {
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            ( nurl_print label )
            ( nurl_print ` unexpected-ok\n` )
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
            = failures + failures 1
        }
        F e → {
            ( nurl_print label )
            ( nurl_print ` ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e {
                DbChecksumMismatch → {}
                DbBadMagic → {}
                DbManifestMismatch → {}
                DbLengthMismatch → {}
                _ → = failures + failures 1
            }
        }
    }
    ( env_config_free cfg )
    ^ failures
}

@ corruption_expect_manifest_failure s dir → i {
    : ~ i failures 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            ( nurl_print `manifest-mismatch unexpected-ok\n` )
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { T _ → {} F _ → {} }
            = failures + failures 1
        }
        F e → {
            ( nurl_print `manifest-mismatch ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e { DbManifestMismatch → {} _ → = failures + failures 1 }
        }
    }
    ( env_config_free cfg )
    ^ failures
}

@ main → i {
    : ~ i exit_code 0

    : s tail_dir `nurl_db_page_corruption_tail`
    ( cleanup_corruption_matrix_dir tail_dir )
    : !v NurlDbErr tail_fixture ( corruption_write_basic_env tail_dir F )
    ?? tail_fixture { F e → { ( nurl_print `tail-fixture ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 } T _ → {} }
    ( corruption_append_tail tail_dir )
    ? != ( corruption_reopen_value tail_dir `recoverable-tail` ) 0 { = exit_code 2 } {}

    : s wal_dir `nurl_db_page_corruption_wal`
    ( cleanup_corruption_matrix_dir wal_dir )
    : !v NurlDbErr wal_fixture ( corruption_write_basic_env wal_dir F )
    ?? wal_fixture { F e → { ( nurl_print `wal-fixture ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
    ( corruption_flip_log_byte wal_dir )
    ? != ( corruption_expect_open_failure wal_dir `corrupt-wal` ) 0 { = exit_code 4 } {}

    : s page_dir `nurl_db_page_corruption_page`
    ( cleanup_corruption_matrix_dir page_dir )
    : !v NurlDbErr page_fixture ( corruption_write_basic_env page_dir F )
    ?? page_fixture { F e → { ( nurl_print `page-fixture ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → {} }
    ( corruption_flip_root_page_magic page_dir )
    ? != ( corruption_expect_open_failure page_dir `corrupt-page` ) 0 { = exit_code 6 } {}

    : s manifest_dir `nurl_db_page_corruption_manifest`
    ( cleanup_corruption_matrix_dir manifest_dir )
    : !v NurlDbErr manifest_fixture ( corruption_write_basic_env manifest_dir T )
    ?? manifest_fixture { F e → { ( nurl_print `manifest-fixture ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 } T _ → {} }
    : String manifest_path ( manifest_file_path manifest_dir )
    : !v IoErr wr ( write_file ( string_data manifest_path ) `NURLDB-MANIFEST-1\nengine=legacy\n` )
    ?? wr { T _ → {} F _ → = exit_code 8 }
    ( string_free manifest_path )
    ? != ( corruption_expect_manifest_failure manifest_dir ) 0 { = exit_code 9 } {}

    ( cleanup_corruption_matrix_dir tail_dir )
    ( cleanup_corruption_matrix_dir wal_dir )
    ( cleanup_corruption_matrix_dir page_dir )
    ( cleanup_corruption_matrix_dir manifest_dir )
    ^ exit_code
}
