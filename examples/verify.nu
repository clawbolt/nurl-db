$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_verify_example s dir → v {
    : ~ i k 0
    ~ < k 16 {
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
    : s dir `verify-example.ndb.env`
    ( cleanup_verify_example dir )
    : EnvConfig cfg ( env_config_default dir )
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
                    : !v NurlDbErr _ ( database_put_str db `health` `green` )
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
    : !VerifyReport NurlDbErr report_r ( verify_home dir )
    ?? report_r {
        F e → { ( nurl_print `verify failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_verify_example dir ) ^ 1 }
        T report → {
            ( nurl_print `verify ok: dbs=` )
            ( nurl_print ( nurl_str_int . report database_count ) )
            ( nurl_print ` keys=` )
            ( nurl_print ( nurl_str_int . report key_count ) )
            ( nurl_print ` wal-bytes=` )
            ( nurl_print ( nurl_str_int . report wal_bytes ) )
            ( nurl_print ` page-bytes=` )
            ( nurl_print ( nurl_str_int . report page_file_bytes ) )
            ( nurl_print `\n` )
        }
    }
    ( cleanup_verify_example dir )
    ^ 0
}
