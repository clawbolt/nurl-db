$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_log_dir s dir → v {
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

@ main → i {
    : s dir `nurl_db_log_test_env`
    ( cleanup_log_dir dir )

    : EnvConfig cfg ( env_config_default dir )
    = . cfg log_file_max 64
    = . cfg durability @ DurabilityPolicy { NoSync }
    : !LogManager NurlDbErr opened ( log_open cfg )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T log → {
            : ( Vec u ) p1 ( format_payload_empty )
            : !i NurlDbErr a1 ( log_append_record log ( ndb_record_commit ) 1 0 p1 )
            ( vec_free [u] p1 )
            : ( Vec u ) p2 ( format_payload_empty )
            : !i NurlDbErr a2 ( log_append_record log ( ndb_record_abort ) 2 0 p2 )
            ( vec_free [u] p2 )
            : ( Vec u ) p3 ( format_payload_empty )
            : !i NurlDbErr a3 ( log_append_record log ( ndb_record_checkpoint ) 0 0 p3 )
            ( vec_free [u] p3 )
            ?? a1 {
                T l1 → {
                    ?? a2 {
                        T l2 → {
                            ?? a3 {
                                T l3 → {
                                    ( nurl_print `lsns ` )
                                    ( nurl_print ( nurl_str_int l1 ) )
                                    ( nurl_print `,` )
                                    ( nurl_print ( nurl_str_int l2 ) )
                                    ( nurl_print `,` )
                                    ( nurl_print ( nurl_str_int l3 ) )
                                    ( nurl_print `\n` )
                                }
                                F e → { ( nurl_print `append3 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                            }
                        }
                        F e → { ( nurl_print `append2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                    }
                }
                F e → { ( nurl_print `append1 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            ( nurl_print `current file ` )
            ( nurl_print ( nurl_str_int ( log_current_file log ) ) )
            ( nurl_print ` next ` )
            ( nurl_print ( nurl_str_int ( log_next_lsn log ) ) )
            ( nurl_print `\n` )
            : !v NurlDbErr close_r ( log_close log )
            ?? close_r { T _ → ( nurl_print `close ok\n` ) F e → { ( nurl_print `close err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
        }
    }

    : String f0 ( log_file_path dir 0 )
    : String f1 ( log_file_path dir 1 )
    : String f2 ( log_file_path dir 2 )
    ( nurl_print `files ` )
    ( nurl_print ? ( file_exists ( string_data f0 ) ) `0` `x` )
    ( nurl_print ? ( file_exists ( string_data f1 ) ) `1` `x` )
    ( nurl_print ? ( file_exists ( string_data f2 ) ) `2` `x` )
    ( nurl_print `\n` )

    : !LogScanResult NurlDbErr scan1 ( log_scan_home dir )
    ?? scan1 {
        T s → {
            ( nurl_print `scan count ` )
            ( nurl_print ( nurl_str_int ( vec_len [NdbRecord] . s records ) ) )
            ( nurl_print ` max ` )
            ( nurl_print ( nurl_str_int . s max_lsn ) )
            ( nurl_print ` files ` )
            ( nurl_print ( nurl_str_int . s file_count ) )
            ( nurl_print `\n` )
            ( log_scan_result_free s )
        }
        F e → { ( nurl_print `scan err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) tail ( bytes_from_str `abc` )
    : !v IoErr tail_w ( append_file_bytes ( string_data f2 ) tail )
    ( vec_free [u] tail )
    ?? tail_w { T _ → {} F _ → {} }
    : !LogScanResult NurlDbErr scan2 ( log_scan_home dir )
    ?? scan2 {
        T s → {
            ( nurl_print `partial tail count ` )
            ( nurl_print ( nurl_str_int ( vec_len [NdbRecord] . s records ) ) )
            ( nurl_print `\n` )
            ( log_scan_result_free s )
        }
        F e → { ( nurl_print `partial tail err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !LogManager NurlDbErr reopened ( log_open cfg )
    ?? reopened {
        F e → { ( nurl_print `reopen err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T log2 → {
            : ( Vec u ) p4 ( format_payload_empty )
            : !i NurlDbErr a4 ( log_append_record log2 ( ndb_record_commit ) 4 0 p4 )
            ( vec_free [u] p4 )
            ?? a4 {
                T l4 → {
                    ( nurl_print `reopen append ` )
                    ( nurl_print ( nurl_str_int l4 ) )
                    ( nurl_print `\n` )
                }
                F e → { ( nurl_print `reopen append err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr close2 ( log_close log2 )
            ?? close2 { T _ → {} F _ → {} }
        }
    }
    : !LogScanResult NurlDbErr scan4 ( log_scan_home dir )
    ?? scan4 {
        T s → {
            ( nurl_print `after reopen count ` )
            ( nurl_print ( nurl_str_int ( vec_len [NdbRecord] . s records ) ) )
            ( nurl_print ` max ` )
            ( nurl_print ( nurl_str_int . s max_lsn ) )
            ( nurl_print `\n` )
            ( log_scan_result_free s )
        }
        F e → { ( nurl_print `after reopen err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) mid_tail ( bytes_from_str `z` )
    : !v IoErr mid_w ( append_file_bytes ( string_data f1 ) mid_tail )
    ( vec_free [u] mid_tail )
    ?? mid_w { T _ → {} F _ → {} }
    : !LogScanResult NurlDbErr scan_mid ( log_scan_home dir )
    ?? scan_mid {
        T s → {
            ( nurl_print `middle partial unexpected ok ` )
            ( nurl_print ( nurl_str_int ( vec_len [NdbRecord] . s records ) ) )
            ( nurl_print `\n` )
            ( log_scan_result_free s )
        }
        F e → { ( nurl_print `middle partial ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : !DurableFile IoErr cf ( durable_file_open ( string_data f0 ) `r+b` )
    ?? cf {
        T cfh → {
            : ( Vec u ) one ( vec_with_cap [u] 1 )
            ( vec_push [u] one # u 123 )
            : !v IoErr wr ( durable_file_write_at cfh 39 one )
            ( vec_free [u] one )
            ?? wr { T _ → {} F _ → {} }
            : !v IoErr cl ( durable_file_close cfh )
            ?? cl { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    : !LogScanResult NurlDbErr scan3 ( log_scan_home dir )
    ?? scan3 {
        T s → {
            ( nurl_print `corrupt unexpected ok ` )
            ( nurl_print ( nurl_str_int ( vec_len [NdbRecord] . s records ) ) )
            ( nurl_print `\n` )
            ( log_scan_result_free s )
        }
        F e → { ( nurl_print `corrupt ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( string_free f0 )
    ( string_free f1 )
    ( string_free f2 )
    ( env_config_free cfg )
    ( cleanup_log_dir dir )
    ^ 0
}
