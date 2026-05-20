$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_backup_example_dir s dir → v {
    : ~ i k 0
    ~ < k 32 {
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

@ backup_example_open_value s dir → i {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `restore open failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : ?String got ( database_get_str db `important` )
                    ?? got {
                        T value → {
                            ( nurl_print `restored important=` )
                            ( nurl_print ( string_data value ) )
                            ( nurl_print `\n` )
                            ( string_free value )
                        }
                        F empty → { ( string_free empty ) ( nurl_print `restored important=none\n` ) }
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print `restore db failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr _ ( env_close env )
        }
    }
    ( env_config_free cfg )
    ^ 0
}

@ main → i {
    : s source `backup-source-example.ndb.env`
    : s backup `backup-copy-example.ndb.env`
    : s restored `backup-restored-example.ndb.env`
    ( cleanup_backup_example_dir source )
    ( cleanup_backup_example_dir backup )
    ( cleanup_backup_example_dir restored )
    : EnvConfig cfg ( env_config_default source )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr _ ( database_put_str db `important` `durable` )
                    ( database_free db )
                }
                F e → { ( nurl_print `database failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !i NurlDbErr _ ( env_checkpoint env )
            : !v NurlDbErr closed ( env_close env )
            ?? closed { F e → { ( nurl_print `close failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 } T _ → {} }
        }
    }
    ( env_config_free cfg )
    : !BackupStats NurlDbErr b ( backup_home source backup )
    ?? b {
        F e → { ( nurl_print `backup failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T stats → {
            ( nurl_print `backup copied files=` )
            ( nurl_print ( nurl_str_int . stats files_copied ) )
            ( nurl_print ` bytes=` )
            ( nurl_print ( nurl_str_int . stats bytes_copied ) )
            ( nurl_print `\n` )
        }
    }
    : !BackupStats NurlDbErr r ( restore_home backup restored )
    ?? r { F e → { ( nurl_print `restore failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 } T _ → {} }
    : i rc ( backup_example_open_value restored )
    ( cleanup_backup_example_dir source )
    ( cleanup_backup_example_dir backup )
    ( cleanup_backup_example_dir restored )
    ^ rc
}
