$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_verify_dir s dir → v {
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

@ verify_seed_env s dir → !v NurlDbErr {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } }
                T db → {
                    : !v NurlDbErr p1 ( database_put_str db `alpha` `one` )
                    : !v NurlDbErr p2 ( database_put_str db `beta` `two` )
                    ( database_free db )
                    ?? p1 { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
                    ?? p2 { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
                }
            }
            : !i NurlDbErr cp_r ( env_checkpoint env )
            ?? cp_r {
                F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } }
                T _ → {}
            }
            : !v NurlDbErr close_r ( env_close env )
            ( env_config_free cfg )
            ?? close_r { F e → ^ @ !v NurlDbErr { F e } T _ → ^ @ !v NurlDbErr { T 0 } }
        }
    }
}

@ main → i {
    : s dir `nurl_db_verify_test`
    ( cleanup_verify_dir dir )
    : !v NurlDbErr seed ( verify_seed_env dir )
    ?? seed { F e → { ( nurl_print `seed ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 } T _ → {} }

    : !VerifyReport NurlDbErr report_r ( verify_home dir )
    ?? report_r {
        F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_verify_dir dir ) ^ 1 }
        T report → {
            ? ! . report manifest_present { ( nurl_print `verify-missing-manifest\n` ) ( cleanup_verify_dir dir ) ^ 1 } {}
            ? ! . report recoverable_tail { ( nurl_print `verify-tail\n` ) ( cleanup_verify_dir dir ) ^ 1 } {}
            ? != . report database_count 1 { ( nurl_print `verify-db-count\n` ) ( cleanup_verify_dir dir ) ^ 1 } {}
            ? != . report key_count 2 { ( nurl_print `verify-key-count\n` ) ( cleanup_verify_dir dir ) ^ 1 } {}
            ? <= . report page_file_bytes 0 { ( nurl_print `verify-page-bytes\n` ) ( cleanup_verify_dir dir ) ^ 1 } {}
            ( nurl_print `verify-ok records ` )
            ( nurl_print ( nurl_str_int . report record_count ) )
            ( nurl_print ` pages ` )
            ( nurl_print ( nurl_str_int . report page_count ) )
            ( nurl_print `\n` )
        }
    }

    : String manifest ( manifest_file_path dir )
    : !v IoErr corrupt ( write_file ( string_data manifest ) `bad-manifest\n` )
    ( string_free manifest )
    ?? corrupt { F _ → { ( nurl_print `manifest-write-failed\n` ) ( cleanup_verify_dir dir ) ^ 1 } T _ → {} }
    : !VerifyReport NurlDbErr bad_r ( verify_home dir )
    ?? bad_r {
        T _ → { ( nurl_print `verify-missed-bad-manifest\n` ) ( cleanup_verify_dir dir ) ^ 1 }
        F e → {
            ( nurl_print `verify-bad-manifest ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }
    ( cleanup_verify_dir dir )
    ^ 0
}
