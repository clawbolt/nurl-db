$ `nurl-db/src/db.nu`
$ `nurl-db/src/fault.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_log_rotation_failure_dir s dir → v {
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

@ print_rotation_append s label !i NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T lsn → ( nurl_print ( nurl_str_int lsn ) )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_log_rotation_failure_test`
    ( cleanup_log_rotation_failure_dir dir )
    ( fault_reset )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg log_file_max 64
    = . cfg durability @ DurabilityPolicy { NoSync }
    : ~ i exit_code 0

    : !LogManager NurlDbErr opened ( log_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T log → {
            : ( Vec u ) p1 ( format_payload_empty )
            : !i NurlDbErr a1 ( log_append_record log ( ndb_record_commit ) 1 0 p1 )
            ( vec_free [u] p1 )
            ( print_rotation_append `append1` a1 )
            ?? a1 { T l1 → ? != l1 1 { = exit_code 2 } {} F _ → = exit_code 3 }

            ( fault_fail_next ( fault_close ) )
            : ( Vec u ) p2 ( format_payload_empty )
            : !i NurlDbErr a2 ( log_append_record log ( ndb_record_commit ) 2 0 p2 )
            ( vec_free [u] p2 )
            ( print_rotation_append `append2-rotate-fault` a2 )
            ?? a2 { T _ → = exit_code 4 F e → ?? e { DbIo → {} _ → = exit_code 5 } }

            ( nurl_print `state-after-fault file ` )
            ( nurl_print ( nurl_str_int ( log_current_file log ) ) )
            ( nurl_print ` next ` )
            ( nurl_print ( nurl_str_int ( log_next_lsn log ) ) )
            ( nurl_print `\n` )
            ? != ( log_current_file log ) 0 { = exit_code 6 } {}
            ? != ( log_next_lsn log ) 2 { = exit_code 7 } {}

            : ( Vec u ) p3 ( format_payload_empty )
            : !i NurlDbErr a3 ( log_append_record log ( ndb_record_commit ) 3 0 p3 )
            ( vec_free [u] p3 )
            ( print_rotation_append `append3-retry` a3 )
            ?? a3 { T l3 → ? != l3 2 { = exit_code 8 } {} F _ → = exit_code 9 }
            ? != ( log_current_file log ) 1 { = exit_code 10 } {}
            ? != ( log_next_lsn log ) 3 { = exit_code 11 } {}

            : !v NurlDbErr close_r ( log_close log )
            ?? close_r {
                T _ → {}
                F e → {
                    ( nurl_print `close ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    = exit_code 12
                }
            }
        }
    }

    : !LogScanResult NurlDbErr scan_r ( log_scan_home dir )
    ?? scan_r {
        F e → {
            ( nurl_print `scan ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ? == exit_code 0 { = exit_code 13 } {}
        }
        T scan → {
            ( nurl_print `scan-after-retry count ` )
            ( nurl_print ( nurl_str_int ( vec_len [NdbRecord] . scan records ) ) )
            ( nurl_print ` max ` )
            ( nurl_print ( nurl_str_int . scan max_lsn ) )
            ( nurl_print `\n` )
            ? != ( vec_len [NdbRecord] . scan records ) 2 { = exit_code 14 } {}
            ? != . scan max_lsn 2 { = exit_code 15 } {}
            ( log_scan_result_free scan )
        }
    }

    ( env_config_free cfg )
    ( fault_reset )
    ( cleanup_log_rotation_failure_dir dir )
    ^ exit_code
}
