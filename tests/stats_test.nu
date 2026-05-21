$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_stats_dir s dir → v {
    : ~ i k 0
    ~ < k 64 {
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

@ main → i {
    : s dir `nurl_db_stats_test`
    ( cleanup_stats_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 }
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `one` `1` )
                    : !v NurlDbErr p2 ( database_put_str db `two` `2` )
                    ?? p1 { F e → { ( nurl_print `put1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( database_free db ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 } T _ → {} }
                    ?? p2 { F e → { ( nurl_print `put2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( database_free db ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 } T _ → {} }
                    : !DbStats NurlDbErr live_r ( env_stats env )
                    ?? live_r {
                        F e → { ( nurl_print `live-stats ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( database_free db ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 }
                        T live → {
                            ? != . live open_databases 1 { ( nurl_print `live-open-db\n` ) ( database_free db ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 } {}
                            ? != . live key_count 2 { ( nurl_print `live-key-count\n` ) ( database_free db ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 } {}
                            ( nurl_print `live-stats keys ` )
                            ( nurl_print ( nurl_str_int . live key_count ) )
                            ( nurl_print ` wal ` )
                            ( nurl_print ( nurl_str_int . live wal_bytes ) )
                            ( nurl_print `\n` )
                        }
                    }
                    ( database_free db )
                }
            }
            : !i NurlDbErr cp_r ( env_checkpoint env )
            ?? cp_r { F e → { ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 } T _ → {} }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ( cleanup_stats_dir dir ) ^ 1 } T _ → {} }
        }
    }
    ( env_config_free cfg )
    : !DbStats NurlDbErr home_r ( stats_home dir )
    ?? home_r {
        F e → { ( nurl_print `home-stats ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_stats_dir dir ) ^ 1 }
        T stats → {
            ? != . stats database_count 1 { ( nurl_print `home-db-count\n` ) ( cleanup_stats_dir dir ) ^ 1 } {}
            ? != . stats key_count 2 { ( nurl_print `home-key-count\n` ) ( cleanup_stats_dir dir ) ^ 1 } {}
            ? <= . stats page_file_bytes 0 { ( nurl_print `home-page-bytes\n` ) ( cleanup_stats_dir dir ) ^ 1 } {}
            ( nurl_print `home-stats files ` )
            ( nurl_print ( nurl_str_int . stats wal_file_count ) )
            ( nurl_print ` checkpoint-age ` )
            ( nurl_print ( nurl_str_int . stats checkpoint_age ) )
            ( nurl_print `\n` )
        }
    }
    ( cleanup_stats_dir dir )
    ^ 0
}
