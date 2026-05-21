$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_compat_policy_dir s dir → v {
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
    : s dir `nurl_db_compatibility_policy_test`
    ( cleanup_compat_policy_dir dir )
    : ~ i exit_code 0

    ( nurl_print `versions package ` )
    ( nurl_print ( nurl_db_package_version ) )
    ( nurl_print ` wal ` )
    ( nurl_print ( nurl_str_int ( ndb_format_version ) ) )
    ( nurl_print ` page ` )
    ( nurl_print ( nurl_str_int ( page_format_version ) ) )
    ( nurl_print ` checkpoint ` )
    ( nurl_print ( nurl_str_int ( page_catalog_rootmap_freelist_checkpoint_version ) ) )
    ( nurl_print `\n` )
    ? != ( ndb_format_version ) 1 { = exit_code 10 } {}
    ? != ( page_format_version ) 1 { = exit_code 11 } {}
    ? != ( page_default_size ) 4096 { = exit_code 12 } {}
    ? != ( page_catalog_rootmap_freelist_checkpoint_version ) 4 { = exit_code 13 } {}

    ? == exit_code 0 {
        : EnvConfig cfg ( env_config_default dir )
        = . cfg engine @ StorageEngine { PageV2 }
        = . cfg durability @ DurabilityPolicy { Sync }
        = . cfg production T
        : !Environment NurlDbErr opened ( env_open cfg )
        ?? opened {
            F e → {
                ( nurl_print `open ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                = exit_code 20
            }
            T env → {
                : !v NurlDbErr closed ( env_close env )
                ?? closed { T _ → {} F _ → = exit_code 21 }
            }
        }
        ( env_config_free cfg )
    } {}

    ? == exit_code 0 {
        : String manifest ( manifest_file_path dir )
        : !String IoErr read_r ( read_file ( string_data manifest ) )
        ?? read_r {
            F _ → = exit_code 30
            T content → {
                ? ! ( string_contains content `NURLDB-MANIFEST-1` ) { = exit_code 31 } {}
                ? ! ( string_contains content `engine=page-v2` ) { = exit_code 32 } {}
                ? ! ( string_contains content `durability=sync` ) { = exit_code 33 } {}
                ? ! ( string_contains content `page-size=4096` ) { = exit_code 34 } {}
                ? ! ( string_contains content `page-file=pages-v2.ndp` ) { = exit_code 35 } {}
                ? ! ( string_contains content `log-magic=NDB1` ) { = exit_code 36 } {}
                ( string_free content )
            }
        }
        ( string_free manifest )
    } {}

    ? == exit_code 0 {
        : String manifest2 ( manifest_file_path dir )
        : !v IoErr wr ( write_file ( string_data manifest2 ) `NURLDB-MANIFEST-1\nengine=page-v2\ndurability=sync\npage-size=8192\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=clean\n` )
        ( string_free manifest2 )
        ?? wr { F _ → = exit_code 40 T _ → {} }
        : EnvConfig cfg2 ( env_config_default dir )
        = . cfg2 engine @ StorageEngine { PageV2 }
        = . cfg2 durability @ DurabilityPolicy { Sync }
        = . cfg2 production T
        : !Environment NurlDbErr reopened ( env_open cfg2 )
        ?? reopened {
            T env2 → {
                ( nurl_print `mismatch-unexpected\n` )
                : !v NurlDbErr _ ( env_close env2 )
                = exit_code 41
            }
            F e → {
                ( nurl_print `mismatch ` )
                ( nurl_print ( ndb_err_msg e ) )
                ( nurl_print `\n` )
                ?? e {
                    DbManifestMismatch → {}
                    _ → = exit_code 42
                }
            }
        }
        ( env_config_free cfg2 )
    } {}

    ( cleanup_compat_policy_dir dir )
    ^ exit_code
}
