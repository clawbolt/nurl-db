$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_manifest_exact_dir s dir → v {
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

@ expect_manifest_reject s dir EnvConfig cfg s label s payload → i {
    : String manifest ( manifest_file_path dir )
    : !v IoErr wr ( write_file ( string_data manifest ) payload )
    ( string_free manifest )
    ?? wr {
        F _ → {
            ( nurl_print label )
            ( nurl_print ` write-failed\n` )
            ^ 1
        }
        T _ → {}
    }
    : ~ i failed 0
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        T env → {
            ( nurl_print label )
            ( nurl_print ` open-unexpected\n` )
            : !v NurlDbErr _ ( env_close env )
            = failed 1
        }
        F e → {
            ( nurl_print label )
            ( nurl_print ` open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e { DbManifestMismatch → {} _ → = failed 1 }
        }
    }
    : !VerifyReport NurlDbErr verify_r ( verify_home dir )
    ?? verify_r {
        T _ → {
            ( nurl_print label )
            ( nurl_print ` verify-unexpected\n` )
            = failed 1
        }
        F e → {
            ( nurl_print label )
            ( nurl_print ` verify ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e { DbManifestMismatch → {} _ → = failed 1 }
        }
    }
    ^ failed
}

@ main → i {
    : s dir `nurl_db_manifest_exact_test`
    ( cleanup_manifest_exact_dir dir )
    : ~ i exit_code 0
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T

    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `seed-open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T env → {
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F e → { ( nurl_print `seed-close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 } }
        }
    }

    ? == exit_code 0 {
        ? != ( expect_manifest_reject dir cfg `hidden-token` `NURLDB-MANIFEST-1\nengine=legacy\nengine=page-v2\ndurability=sync\npage-size=4096\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=clean\n` ) 0 { = exit_code 10 } {}
        ? != ( expect_manifest_reject dir cfg `duplicate-key` `NURLDB-MANIFEST-1\nengine=page-v2\ndurability=sync\npage-size=8192\npage-size=4096\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=clean\n` ) 0 { = exit_code 11 } {}
        ? != ( expect_manifest_reject dir cfg `wrong-engine` `NURLDB-MANIFEST-1\nengine=legacy\ndurability=sync\npage-size=4096\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=clean\n` ) 0 { = exit_code 12 } {}
        ? != ( expect_manifest_reject dir cfg `wrong-durability` `NURLDB-MANIFEST-1\nengine=page-v2\ndurability=no-sync\npage-size=4096\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=clean\n` ) 0 { = exit_code 13 } {}
        ? != ( expect_manifest_reject dir cfg `wrong-page-size` `NURLDB-MANIFEST-1\nengine=page-v2\ndurability=sync\npage-size=8192\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=clean\n` ) 0 { = exit_code 14 } {}
        ? != ( expect_manifest_reject dir cfg `bad-state` `NURLDB-MANIFEST-1\nengine=page-v2\ndurability=sync\npage-size=4096\npage-file=pages-v2.ndp\nlog-magic=NDB1\nstate=almost-clean\n` ) 0 { = exit_code 15 } {}
    } {}

    ( env_config_free cfg )
    ( cleanup_manifest_exact_dir dir )
    ^ exit_code
}
