$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`

@ cleanup_salvage_dir s dir → v {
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

@ salvage_seed s dir → !v NurlDbErr {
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
                    : !v NurlDbErr p1 ( database_put_str db `survivor` `wal-value` )
                    : !v NurlDbErr p2 ( database_put_str db `other` `still-here` )
                    ( database_free db )
                    ?? p1 { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
                    ?? p2 { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
                }
            }
            : !i NurlDbErr cp_r ( env_checkpoint env )
            ?? cp_r { F e → { : !v NurlDbErr _ ( env_close env ) ( env_config_free cfg ) ^ @ !v NurlDbErr { F e } } T _ → {} }
            : !v NurlDbErr close_r ( env_close env )
            ( env_config_free cfg )
            ?? close_r { F e → ^ @ !v NurlDbErr { F e } T _ → ^ @ !v NurlDbErr { T 0 } }
        }
    }
}

@ salvage_has_entry ( Vec PageCatalogKv ) entries s key_s s value_s → b {
    : ~ b found F
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogKv] entries ) {
        : ?PageCatalogKv got ( vec_get [PageCatalogKv] entries k )
        ?? got {
            T kv → {
                : String key ( bytes_to_str . kv key )
                : String value ( bytes_to_str . kv value )
                ? & == ( nurl_str_eq ( string_data key ) key_s ) 1 == ( nurl_str_eq ( string_data value ) value_s ) 1 {
                    = found T
                } {}
                ( string_free key )
                ( string_free value )
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ found
}

@ main → i {
    : s dir `nurl_db_salvage_test`
    ( cleanup_salvage_dir dir )
    : !v NurlDbErr seed ( salvage_seed dir )
    ?? seed { F e → { ( nurl_print `seed ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_salvage_dir dir ) ^ 1 } T _ → {} }
    : String page_path ( page_file_path dir )
    : !v IoErr rm_page ( file_delete ( string_data page_path ) )
    ( string_free page_path )
    ?? rm_page { F _ → { ( nurl_print `page-delete-failed\n` ) ( cleanup_salvage_dir dir ) ^ 1 } T _ → {} }

    : !VerifyReport NurlDbErr verify_r ( verify_home dir )
    ?? verify_r {
        T _ → { ( nurl_print `verify-should-fail-without-page-file\n` ) ( cleanup_salvage_dir dir ) ^ 1 }
        F e → {
            ( nurl_print `verify-after-page-delete ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }

    : !( Vec PageCatalogKv ) NurlDbErr salvaged_r ( salvage_home dir )
    ?? salvaged_r {
        F e → { ( nurl_print `salvage ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( cleanup_salvage_dir dir ) ^ 1 }
        T entries → {
            ? ! ( salvage_has_entry entries `survivor` `wal-value` ) {
                ( nurl_print `salvage-missing-survivor\n` )
                ( salvage_entries_free entries )
                ( cleanup_salvage_dir dir )
                ^ 1
            } {}
            ( nurl_print `salvage entries ` )
            ( nurl_print ( nurl_str_int ( vec_len [PageCatalogKv] entries ) ) )
            ( nurl_print `\n` )
            ( salvage_entries_free entries )
        }
    }
    ( cleanup_salvage_dir dir )
    ^ 0
}
