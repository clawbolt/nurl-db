$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_contract_env_dir s dir → v {
    : ~ i k 0
    ~ < k 5 {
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

@ expect_production_profile_error s label EnvConfig cfg → i {
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            ( nurl_print label )
            ( nurl_print ` unexpected\n` )
            : !v NurlDbErr _ ( env_close env )
            ^ 1
        }
        F e → {
            ( nurl_print label )
            ( nurl_print ` ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e {
                DbProductionProfile → ^ 0
                _ → ^ 1
            }
        }
    }
}

@ main → i {
    : s dir `nurl_db_page_production_contract_test`
    ( cleanup_contract_env_dir dir )
    : ~ i exit_code 0

    : EnvConfig legacy_prod ( env_config_default dir )
    = . legacy_prod production T
    ? != ( expect_production_profile_error `legacy-production` legacy_prod ) 0 {
        = exit_code 10
    } {}
    ( env_config_free legacy_prod )
    ( cleanup_contract_env_dir dir )

    ? == exit_code 0 {
        : EnvConfig weak_prod ( env_config_default dir )
        = . weak_prod engine @ StorageEngine { PageV2 }
        = . weak_prod durability @ DurabilityPolicy { NoSync }
        = . weak_prod production T
        ? != ( expect_production_profile_error `weak-production` weak_prod ) 0 {
            = exit_code 20
        } {}
        ( env_config_free weak_prod )
        ( cleanup_contract_env_dir dir )
    } {}

    ? == exit_code 0 {
        : EnvConfig experimental ( env_config_default dir )
        = . experimental engine @ StorageEngine { PageV2 }
        = . experimental durability @ DurabilityPolicy { NoSync }
        : !Environment NurlDbErr opened ( env_open experimental )
        ?? opened {
            F e → {
                ( nurl_print `experimental-open ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 30
            }
            T env → {
                ( nurl_print `experimental-open ok\n` )
                : !v NurlDbErr closed ( env_close env )
                ?? closed { T _ → {} F _ → = exit_code 31 }
            }
        }
        ( env_config_free experimental )
    } {}

    ( cleanup_contract_env_dir dir )
    ^ exit_code
}
