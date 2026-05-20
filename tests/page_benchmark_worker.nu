$ `nurl-db/src/db.nu`
$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/int.nu`
$ `stdlib/std/time.nu`
$ `stdlib/ext/env.nu`

@ cleanup_bench_dir s dir → v {
    : ~ i k 0
    ~ < k 256 {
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
    : String owner_lock ( env_owner_lock_path dir )
    ? ( file_exists ( string_data owner_lock ) ) { : !v IoErr _ ( dir_remove ( string_data owner_lock ) ) } {}
    ( string_free owner_lock )
    ? ( file_exists dir ) { : !v IoErr _ ( dir_remove dir ) } {}
}

@ bench_key s prefix i n → String {
    : String key ( string_from prefix )
    ( string_push_int key n )
    ^ key
}

@ bench_value s prefix i n i target_bytes → String {
    : String value ( string_from prefix )
    ( string_push_int value n )
    : ~ i k ( string_len value )
    ~ < k target_bytes {
        ( string_push_str value `x` )
        = k + k 1
    }
    ^ value
}

@ bench_print s workload i count i value_bytes i elapsed_ms s status i extra → v {
    ( nurl_print `benchmark profile=` )
    ( nurl_print ( page_v2_limited_production_profile_name ) )
    ( nurl_print ` workload=` )
    ( nurl_print workload )
    ( nurl_print ` count=` )
    ( nurl_print ( nurl_str_int count ) )
    ( nurl_print ` value_bytes=` )
    ( nurl_print ( nurl_str_int value_bytes ) )
    ( nurl_print ` elapsed_ms=` )
    ( nurl_print ( nurl_str_int elapsed_ms ) )
    ( nurl_print ` status=` )
    ( nurl_print status )
    ( nurl_print ` extra=` )
    ( nurl_print ( nurl_str_int extra ) )
    ( nurl_print `\n` )
}

@ bench_put_loop Database db i count i value_bytes s value_prefix → !v NurlDbErr {
    : ~ i i 0
    ~ < i count {
        : String key ( bench_key `bk` i )
        : String value ( bench_value value_prefix i value_bytes )
        : !v NurlDbErr put_r ( database_put_str db ( string_data key ) ( string_data value ) )
        ( string_free key )
        ( string_free value )
        ?? put_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
        = i + i 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ bench_get_loop Database db i count → !i NurlDbErr {
    : ~ i found 0
    : ~ i i 0
    ~ < i count {
        : String key ( bench_key `bk` i )
        : ?String got ( database_get_str db ( string_data key ) )
        ( string_free key )
        ?? got {
            T value → { = found + found 1 ( string_free value ) }
            F empty → ( string_free empty )
        }
        = i + i 1
    }
    ^ @ !i NurlDbErr { T found }
}

@ bench_delete_loop Database db i count → !i NurlDbErr {
    : ~ i removed 0
    : ~ i i 0
    ~ < i count {
        : String key ( bench_key `bk` i )
        : !b NurlDbErr del_r ( database_delete_str db ( string_data key ) )
        ( string_free key )
        ?? del_r {
            F e → ^ @ !i NurlDbErr { F e }
            T ok → ? ok { = removed + removed 1 } {}
        }
        = i + i 1
    }
    ^ @ !i NurlDbErr { T removed }
}

@ bench_scan_count Database db → i {
    : Cursor cur ( cursor_open db )
    : ~ i n 0
    : ~ b ok ( cursor_first cur )
    ~ ok {
        = n + n 1
        = ok ( cursor_next cur )
    }
    ( cursor_free cur )
    ^ n
}

@ bench_tx_batch Environment env Database db i count i value_bytes → !v NurlDbErr {
    : !Transaction NurlDbErr tx_r ( transaction_begin env )
    ?? tx_r {
        F e → ^ @ !v NurlDbErr { F e }
        T tx → {
            : ~ i i 0
            ~ < i count {
                : String key ( bench_key `tx` i )
                : String value ( bench_value `txv` i value_bytes )
                : !v NurlDbErr put_r ( transaction_put_str tx db ( string_data key ) ( string_data value ) )
                ( string_free key )
                ( string_free value )
                ?? put_r {
                    F e → {
                        ( transaction_free tx )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
                = i + i 1
            }
            : !v NurlDbErr commit_r ( transaction_commit tx )
            ( transaction_free tx )
            ^ commit_r
        }
    }
}

@ bench_open_env s dir → !Environment NurlDbErr {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    = . cfg log_file_max 512
    : !Environment NurlDbErr opened ( env_open cfg )
    ( env_config_free cfg )
    ^ opened
}

@ run_benchmark i count i value_bytes → i {
    : s dir `nurl_db_page_benchmark_worker`
    : s backup_dir `nurl_db_page_benchmark_backup`
    : s restore_dir `nurl_db_page_benchmark_restore`
    ( cleanup_bench_dir dir )
    ( cleanup_bench_dir backup_dir )
    ( cleanup_bench_dir restore_dir )
    : ~ i exit_code 0
    : !Environment NurlDbErr opened ( bench_open_env dir )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 }
                T db → {
                    : i t_put ( monotonic_ns )
                    : !v NurlDbErr put_r ( bench_put_loop db count value_bytes `pv` )
                    : i put_ms ( elapsed_ms_since t_put )
                    ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → ( bench_print `put` count value_bytes put_ms `ok` ( database_count db ) ) }

                    : i t_get ( monotonic_ns )
                    : !i NurlDbErr get_r ( bench_get_loop db count )
                    : i get_ms ( elapsed_ms_since t_get )
                    ?? get_r { F e → { ( nurl_print `get ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T found → ( bench_print `point-get` count value_bytes get_ms `ok` found ) }

                    : i t_update ( monotonic_ns )
                    : !v NurlDbErr update_r ( bench_put_loop db count value_bytes `uv` )
                    : i update_ms ( elapsed_ms_since t_update )
                    ?? update_r { F e → { ( nurl_print `update ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 5 } T _ → ( bench_print `update` count value_bytes update_ms `ok` ( database_count db ) ) }

                    : i t_tx ( monotonic_ns )
                    : !v NurlDbErr tx_r ( bench_tx_batch env db count value_bytes )
                    : i tx_ms ( elapsed_ms_since t_tx )
                    ?? tx_r { F e → { ( nurl_print `tx-batch ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 6 } T _ → ( bench_print `transaction-batch` count value_bytes tx_ms `ok` ( database_count db ) ) }

                    : i t_scan ( monotonic_ns )
                    : i scan_n ( bench_scan_count db )
                    : i scan_ms ( elapsed_ms_since t_scan )
                    ( bench_print `ordered-scan` scan_n value_bytes scan_ms `ok` scan_n )

                    : i t_delete ( monotonic_ns )
                    : !i NurlDbErr del_r ( bench_delete_loop db count )
                    : i del_ms ( elapsed_ms_since t_delete )
                    ?? del_r { F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 7 } T removed → ( bench_print `delete` count value_bytes del_ms `ok` removed ) }

                    : i t_checkpoint ( monotonic_ns )
                    : !i NurlDbErr cp_r ( env_checkpoint env )
                    : i cp_ms ( elapsed_ms_since t_checkpoint )
                    ?? cp_r { F e → { ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 } T lsn → ( bench_print `checkpoint` count value_bytes cp_ms `ok` lsn ) }

                    : i t_clean ( monotonic_ns )
                    : !CleanerStats NurlDbErr clean_r ( env_clean env )
                    : i clean_ms ( elapsed_ms_since t_clean )
                    ?? clean_r { F e → { ( nurl_print `clean ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 9 } T stats → ( bench_print `clean` count value_bytes clean_ms `ok` . stats files_removed ) }

                    ( database_free db )
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 10 } T _ → {} }
        }
    }

    ? == exit_code 0 {
        : i t_recovery ( monotonic_ns )
        : !Environment NurlDbErr reopened ( bench_open_env dir )
        ?? reopened {
            F e → { ( nurl_print `recovery-open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 11 }
            T env2 → {
                : !Database NurlDbErr db2_r ( env_open_database env2 `main` )
                ?? db2_r {
                    F e → { ( nurl_print `recovery-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 12 }
                    T db2 → {
                        : i n ( database_count db2 )
                        ( database_free db2 )
                        : i recovery_ms ( elapsed_ms_since t_recovery )
                        ( bench_print `recovery-open` n value_bytes recovery_ms `ok` n )
                    }
                }
                : !v NurlDbErr close2 ( env_close env2 )
                ?? close2 { F e → { ( nurl_print `recovery-close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 13 } T _ → {} }
            }
        }
    } {}

    ? == exit_code 0 {
        : i t_verify ( monotonic_ns )
        : !VerifyReport NurlDbErr verify_r ( verify_home dir )
        : i verify_ms ( elapsed_ms_since t_verify )
        ?? verify_r { F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 14 } T report → ( bench_print `verify` . report key_count value_bytes verify_ms `ok` . report page_count ) }
    } {}

    ? == exit_code 0 {
        : i t_backup ( monotonic_ns )
        : !BackupStats NurlDbErr backup_r ( backup_home dir backup_dir )
        : i backup_ms ( elapsed_ms_since t_backup )
        ?? backup_r { F e → { ( nurl_print `backup ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 15 } T stats → ( bench_print `backup` count value_bytes backup_ms `ok` . stats bytes_copied ) }
    } {}

    ? == exit_code 0 {
        : i t_restore ( monotonic_ns )
        : !BackupStats NurlDbErr restore_r ( restore_home backup_dir restore_dir )
        : i restore_ms ( elapsed_ms_since t_restore )
        ?? restore_r { F e → { ( nurl_print `restore ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 16 } T stats → ( bench_print `restore` count value_bytes restore_ms `ok` . stats bytes_copied ) }
    } {}

    ( cleanup_bench_dir dir )
    ( cleanup_bench_dir backup_dir )
    ( cleanup_bench_dir restore_dir )
    ^ exit_code
}

@ main → i {
    : ~ i count 96
    : ~ i value_bytes 64
    ? > ( env_args_count ) 1 {
        : String count_arg ( env_arg 1 )
        : !i ParseErr parsed ( int_parse ( string_data count_arg ) )
        ?? parsed { T n → ? > n 0 { = count n } {} F _ → {} }
        ( string_free count_arg )
    } {}
    ? > ( env_args_count ) 2 {
        : String value_arg ( env_arg 2 )
        : !i ParseErr parsed_v ( int_parse ( string_data value_arg ) )
        ?? parsed_v { T n → ? > n 0 { = value_bytes n } {} F _ → {} }
        ( string_free value_arg )
    } {}
    ^ ( run_benchmark count value_bytes )
}
