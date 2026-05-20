$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_backup_dir s dir → v {
    : ~ i k 0
    ~ < k 128 {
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

@ backup_get_restored s dir → i {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `restore-open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `restore-db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ 1 }
                T db → {
                    : ?String got ( database_get_str db `backup-key` )
                    ?? got {
                        F empty → { ( string_free empty ) ( nurl_print `restore-missing\n` ) ( database_free db ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ 1 }
                        T value → {
                            ? != ( nurl_str_eq ( string_data value ) `backup-value` ) 1 {
                                ( nurl_print `restore-wrong\n` )
                                ( string_free value )
                                ( database_free db )
                                : !v NurlDbErr _ ( env_close env )
                                ( env_config_free cfg )
                                ^ 1
                            } {}
                            ( nurl_print `restore-value ` )
                            ( nurl_print ( string_data value ) )
                            ( nurl_print `\n` )
                            ( string_free value )
                            ( database_free db )
                        }
                    }
                }
            }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `restore-close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 } T _ → {} }
        }
    }
    ( env_config_free cfg )
    ^ 0
}

@ main → i {
    : s source `nurl_db_backup_source`
    : s backup `nurl_db_backup_copy`
    : s restored `nurl_db_backup_restored`
    ( cleanup_backup_dir source )
    ( cleanup_backup_dir backup )
    ( cleanup_backup_dir restored )
    : EnvConfig cfg ( env_config_default source )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { ( nurl_print `db ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ 1 }
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `backup-key` `backup-value` )
                    ( database_free db )
                    ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ 1 } T _ → {} }
                }
            }
            : !BackupStats NurlDbErr open_backup ( backup_home source backup )
            ?? open_backup {
                T _ → { ( nurl_print `backup-while-open-ok\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ 1 }
                F e → {
                    ( nurl_print `backup-while-open ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !i NurlDbErr cp_r ( env_checkpoint env )
            ?? cp_r { F e → { ( nurl_print `checkpoint ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ 1 } T _ → {} }
            : !v NurlDbErr close_r ( env_close env )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( env_config_free cfg ) ^ 1 } T _ → {} }
        }
    }
    ( env_config_free cfg )

    : !BackupStats NurlDbErr backup_r ( backup_home source backup )
    ?? backup_r {
        F e → { ( nurl_print `backup ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_backup_dir source ) ( cleanup_backup_dir backup ) ^ 1 }
        T stats → {
            ? ! . stats verified { ( nurl_print `backup-not-verified\n` ) ( cleanup_backup_dir source ) ( cleanup_backup_dir backup ) ^ 1 } {}
            ? <= . stats files_copied 0 { ( nurl_print `backup-no-files\n` ) ( cleanup_backup_dir source ) ( cleanup_backup_dir backup ) ^ 1 } {}
            ( nurl_print `backup files ` )
            ( nurl_print ( nurl_str_int . stats files_copied ) )
            ( nurl_print ` logs ` )
            ( nurl_print ( nurl_str_int . stats log_files_copied ) )
            ( nurl_print `\n` )
        }
    }
    : !BackupStats NurlDbErr restore_r ( restore_home backup restored )
    ?? restore_r {
        F e → { ( nurl_print `restore ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_backup_dir source ) ( cleanup_backup_dir backup ) ( cleanup_backup_dir restored ) ^ 1 }
        T _ → {}
    }
    : i check ( backup_get_restored restored )
    ( cleanup_backup_dir source )
    ( cleanup_backup_dir backup )
    ( cleanup_backup_dir restored )
    ^ check
}
