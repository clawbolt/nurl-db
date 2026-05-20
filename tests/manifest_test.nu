$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_manifest_env_dir s dir → v {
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

@ main → i {
    : s dir `nurl_db_manifest_test`
    ( cleanup_manifest_env_dir dir )
    : ~ i exit_code 0

    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg production T
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 10
        }
        T env → {
            : String manifest ( manifest_file_path dir )
            ( nurl_print `manifest-created ` )
            ( nurl_print ? ( file_exists ( string_data manifest ) ) `T` `F` )
            ( nurl_print `\n` )
            ? ! ( file_exists ( string_data manifest ) ) { = exit_code 11 } {}
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → = exit_code 12 }
            : !String IoErr content_r ( read_file ( string_data manifest ) )
            ?? content_r {
                F _ → = exit_code 13
                T content → {
                    ( nurl_print ( string_data content ) )
                    ? ! ( string_contains content `engine=page-v2` ) { = exit_code 14 } {}
                    ? ! ( string_contains content `durability=sync` ) { = exit_code 15 } {}
                    ? ! ( string_contains content `state=clean` ) { = exit_code 19 } {}
                    ( string_free content )
                }
            }
            : !v IoErr dirty ( write_file ( string_data manifest ) `NURLDB-MANIFEST-1\nengine=page-v2\ndurability=sync\npage-size=4096\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=dirty\n` )
            ?? dirty { T _ → {} F _ → = exit_code 32 }
            : !Environment NurlDbErr dirty_reopen ( env_open cfg )
            ?? dirty_reopen {
                T env2 → {
                    ( nurl_print `dirty-reopen ok\n` )
                    : !v NurlDbErr _ ( env_close env2 )
                }
                F e → {
                    ( nurl_print `dirty-reopen ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 33
                }
            }
            : !String IoErr clean_again_r ( read_file ( string_data manifest ) )
            ?? clean_again_r {
                F _ → = exit_code 34
                T clean_again → {
                    ( nurl_print `dirty-after-close ` )
                    ( nurl_print ? ( string_contains clean_again `state=clean` ) `clean` `dirty` )
                    ( nurl_print `\n` )
                    ? ! ( string_contains clean_again `state=clean` ) { = exit_code 35 } {}
                    ( string_free clean_again )
                }
            }
            : !v IoErr corrupt ( write_file ( string_data manifest ) `bad-manifest\n` )
            ?? corrupt { T _ → {} F _ → = exit_code 16 }
            : !Environment NurlDbErr reopened ( env_open cfg )
            ?? reopened {
                T env2 → {
                    ( nurl_print `mismatch unexpected\n` )
                    : !v NurlDbErr _ ( env_close env2 )
                    = exit_code 17
                }
                F e → {
                    ( nurl_print `mismatch ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ?? e {
                        DbManifestMismatch → {}
                        _ → = exit_code 18
                    }
                }
            }
            ( string_free manifest )
        }
    }
    ( env_config_free cfg )

    ( cleanup_manifest_env_dir dir )
    ^ exit_code
}
