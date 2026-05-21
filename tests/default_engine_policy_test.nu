$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_default_policy_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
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
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) { : !v IoErr _ ( dir_remove ( string_data lock_path ) ) } {}
    ( string_free lock_path )
    ? ( file_exists dir ) { : !v IoErr _ ( dir_remove dir ) } {}
}

@ main → i {
    : s dir `nurl_db_default_engine_policy_test`
    ( cleanup_default_policy_dir dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    ( nurl_print `default-engine ` )
    ( nurl_print ( storage_engine_name . cfg engine ) )
    ( nurl_print ` production ` )
    ( nurl_print ? . cfg production `T` `F` )
    ( nurl_print `\n` )
    ?? . cfg engine {
        Legacy → {}
        PageV2 → = exit_code 10
    }
    ? . cfg production { = exit_code 11 } {}
    ( nurl_print `limited-profile ` )
    ( nurl_print ( page_v2_limited_production_profile_name ) )
    ( nurl_print ` max-records ` )
    ( nurl_print ( nurl_str_int ( page_v2_limited_production_max_records ) ) )
    ( nurl_print `\n` )
    ( env_config_free cfg )

    ? == exit_code 0 {
        : EnvConfig prod ( env_config_default dir )
        = . prod production T
        : !Environment NurlDbErr opened ( env_open prod )
        ?? opened {
            T env → {
                ( nurl_print `default-production-unexpected\n` )
                : !v NurlDbErr _ ( env_close env )
                = exit_code 20
            }
            F e → {
                ( nurl_print `default-production ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                ?? e {
                    DbProductionProfile → {}
                    _ → = exit_code 21
                }
            }
        }
        ( env_config_free prod )
    } {}

    ? == exit_code 0 {
        : EnvConfig opt ( env_config_default dir )
        = . opt engine @ StorageEngine { PageV2 }
        = . opt durability @ DurabilityPolicy { Sync }
        = . opt production T
        : !Environment NurlDbErr opened2 ( env_open opt )
        ?? opened2 {
            F e → {
                ( nurl_print `opt-in-production ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 30
            }
            T env2 → {
                ( nurl_print `opt-in-production ok\n` )
                : !v NurlDbErr closed ( env_close env2 )
                ?? closed { T _ → {} F _ → = exit_code 31 }
            }
        }
        ( env_config_free opt )
    } {}

    ( cleanup_default_policy_dir dir )
    ^ exit_code
}
