$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_legacy_catalog_identity_dir s dir → v {
    : ~ i k 0
    ~ < k 5 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ append_legacy_db_create LogManager log i db_id s name → !i NurlDbErr {
    : ( Vec u ) payload ( format_payload_db_create db_id name )
    : !i NurlDbErr r ( log_append_record log ( ndb_record_db_create ) 0 db_id payload )
    ( vec_free [u] payload )
    ^ r
}

@ main → i {
    : s dir `nurl_db_legacy_catalog_identity_test`
    ( cleanup_legacy_catalog_identity_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    : ~ i exit_code 0

    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → {
            ( nurl_print `log-open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T log → {
            : !i NurlDbErr a1 ( append_legacy_db_create log 1 `alpha` )
            : !i NurlDbErr a2 ( append_legacy_db_create log 1 `beta` )
            ?? a1 { F e → { ( nurl_print `append-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 2 } T _ → {} }
            ?? a2 { F e → { ( nurl_print `append-beta ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 3 } T _ → {} }
            : !v NurlDbErr close_r ( log_close log )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 4 } T _ → {} }
        }
    }

    : !Environment NurlDbErr open_r ( env_open cfg )
    ?? open_r {
        T env → {
            ( nurl_print `legacy-duplicate-id unexpected\n` )
            : !v NurlDbErr _ ( env_close env )
            ? == exit_code 0 { = exit_code 5 } {}
        }
        F e → {
            ( nurl_print `legacy-duplicate-id ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e { DbBadFormat → {} _ → ? == exit_code 0 { = exit_code 6 } {} }
        }
    }

    ( env_config_free cfg )
    ( cleanup_legacy_catalog_identity_dir dir )
    ^ exit_code
}
