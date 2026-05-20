$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_format_compat_dir s dir → v {
    : ~ i k 0
    ~ < k 8 {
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

@ latest_payload_version s dir → i {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home dir )
    ?? scan_r {
        F _ → ^ -1
        T scan → {
            : ~ i version -1
            : ~ i k 0
            ~ < k ( vec_len [NdbRecord] . scan records ) {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → {
                        ? == . rec kind ( ndb_record_page_checkpoint ) {
                            : !i NurlDbErr v_r ( page_catalog_payload_version . rec payload )
                            ?? v_r { T v → = version v F _ → {} }
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( log_scan_result_free scan )
            ^ version
        }
    }
}

@ main → i {
    : s dir1 `nurl_db_page_format_compat_v1`
    : s dir2 `nurl_db_page_format_compat_v2`
    ( cleanup_page_format_compat_dir dir1 )
    ( cleanup_page_format_compat_dir dir2 )
    : EnvConfig cfg1 ( env_config_default dir1 )
    : !LogManager NurlDbErr log1_r ( log_open cfg1 )
    ?? log1_r {
        T log1 → {
            : !PageCatalog NurlDbErr cat1_r ( page_catalog_new 192 )
            ?? cat1_r {
                T cat1 → {
                    : !i NurlDbErr cp1 ( page_catalog_checkpoint cat1 log1 )
                    ?? cp1 { T _ → {} F _ → {} }
                    ( page_catalog_free cat1 )
                }
                F _ → {}
            }
            : !v NurlDbErr _ ( log_close log1 )
        }
        F _ → {}
    }
    ( env_config_free cfg1 )
    ( nurl_print `compat-v1-version ` )
    ( nurl_print ( nurl_str_int ( latest_payload_version dir1 ) ) )
    ( nurl_print `\n` )

    : EnvConfig cfg2 ( env_config_default dir2 )
    : !LogManager NurlDbErr log2_r ( log_open cfg2 )
    ?? log2_r {
        T log2 → {
            : !PageCatalog NurlDbErr cat2_r ( page_catalog_new 192 )
            ?? cat2_r {
                T cat2 → {
                    : !i NurlDbErr cp2 ( page_catalog_checkpoint_home cat2 log2 dir2 )
                    ?? cp2 { T _ → {} F _ → {} }
                    ( page_catalog_free cat2 )
                }
                F _ → {}
            }
            : !v NurlDbErr _ ( log_close log2 )
        }
        F _ → {}
    }
    ( env_config_free cfg2 )
    ( nurl_print `compat-v3-version ` )
    ( nurl_print ( nurl_str_int ( latest_payload_version dir2 ) ) )
    ( nurl_print `\n` )
    : ~ i exit_code 0
    ? != ( latest_payload_version dir1 ) 1 { = exit_code 1 } {}
    ? != ( latest_payload_version dir2 ) 3 { = exit_code 2 } {}
    ( cleanup_page_format_compat_dir dir1 )
    ( cleanup_page_format_compat_dir dir2 )
    ^ exit_code
}
