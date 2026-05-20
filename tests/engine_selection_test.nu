$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_engine_selection_dir s dir → v {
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
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ main → i {
    : s dir `nurl_db_engine_selection_test`
    ( cleanup_engine_selection_dir dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }
    ( nurl_print `default-engine ` )
    ( nurl_print ( storage_engine_name . cfg engine ) )
    ( nurl_print `\n` )
    ?? . cfg engine {
        Legacy → {}
        PageV2 → = exit_code 10
    }

    ? == exit_code 0 {
        : !Environment NurlDbErr opened ( env_open cfg )
        ?? opened {
            T env → {
                ( nurl_print `legacy-open ok\n` )
                : !v NurlDbErr closed ( env_close env )
                ?? closed { T _ → {} F _ → = exit_code 11 }
            }
            F e → {
                ( nurl_print `legacy-open ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 12
            }
        }
    } {}

    ? == exit_code 0 {
        = . cfg engine @ StorageEngine { PageV2 }
        ( nurl_print `selected-engine ` )
        ( nurl_print ( storage_engine_name . cfg engine ) )
        ( nurl_print `\n` )
        : !Environment NurlDbErr v2_open ( env_open cfg )
        ?? v2_open {
            T env2 → {
                ( nurl_print `page-v2-open ok\n` )
                : !v NurlDbErr closed2 ( env_close env2 )
                ?? closed2 { T _ → {} F _ → = exit_code 20 }
            }
            F e → {
                ( nurl_print `page-v2 ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 21
            }
        }
    } {}

    ? == exit_code 0 {
        = . cfg engine @ StorageEngine { Legacy }
        : !Environment NurlDbErr reopened ( env_open cfg )
        ?? reopened {
            T env3 → {
                ( nurl_print `legacy-after-v2-fail ok\n` )
                : !v NurlDbErr closed3 ( env_close env3 )
                ?? closed3 { T _ → {} F _ → = exit_code 30 }
            }
            F e → {
                ( nurl_print `legacy-after-v2-fail ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 31
            }
        }
    } {}

    ( env_config_free cfg )
    ( cleanup_engine_selection_dir dir )
    ^ exit_code
}
