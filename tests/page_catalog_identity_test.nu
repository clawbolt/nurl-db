$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`

@ cleanup_page_catalog_identity_dir s dir → v {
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

@ print_identity_v s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ duplicate_identity_payload → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] 128 )
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 67 )
    ( vec_push [u] out # u 80 )
    ( vec_push [u] out # u 50 )
    ( bytes_push_u16_be out # u16 ( page_catalog_checkpoint_version ) )
    ( bytes_push_u16_be out # u16 0 )
    ( bytes_push_u64_be out # u64 128 )
    ( bytes_push_u64_be out # u64 2 )
    ( bytes_push_u64_be out # u64 1 )
    ( bytes_push_u32_be out # u32 2 )

    : ( Vec u ) alpha ( bytes_from_str `alpha` )
    ( bytes_push_u64_be out # u64 1 )
    ( bytes_push_u64_be out # u64 0 )
    ( bytes_push_u64_be out # u64 1 )
    ( bytes_push_u32_be out # u32 ( vec_len [u] alpha ) )
    ( vec_extend [u] out alpha )
    ( vec_free [u] alpha )
    ( bytes_push_u32_be out # u32 0 )

    : ( Vec u ) beta ( bytes_from_str `beta` )
    ( bytes_push_u64_be out # u64 1 )
    ( bytes_push_u64_be out # u64 0 )
    ( bytes_push_u64_be out # u64 1 )
    ( bytes_push_u32_be out # u32 ( vec_len [u] beta ) )
    ( vec_extend [u] out beta )
    ( vec_free [u] beta )
    ( bytes_push_u32_be out # u32 0 )
    ^ out
}

@ main → i {
    : ~ i exit_code 0
    : !PageCatalog NurlDbErr cat_r ( page_catalog_new 128 )
    ?? cat_r {
        F e → {
            ( nurl_print `catalog-new ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            = exit_code 1
        }
        T catalog → {
            : !v NurlDbErr alpha ( page_catalog_ensure_db catalog 1 `alpha` )
            : !v NurlDbErr same_id_diff_name ( page_catalog_ensure_db catalog 1 `beta` )
            : !v NurlDbErr same_name_diff_id ( page_catalog_ensure_db catalog 2 `alpha` )
            ( print_identity_v `alpha` alpha )
            ( print_identity_v `same-id-diff-name` same_id_diff_name )
            ( print_identity_v `same-name-diff-id` same_name_diff_id )
            ?? alpha { F _ → = exit_code 2 T _ → {} }
            ?? same_id_diff_name { T _ → = exit_code 3 F e → ?? e { DbBadFormat → {} _ → = exit_code 4 } }
            ?? same_name_diff_id { T _ → = exit_code 5 F e → ?? e { DbBadFormat → {} _ → = exit_code 6 } }

            : ( Vec u ) dup_payload ( duplicate_identity_payload )
            : !v NurlDbErr load_dup ( page_catalog_load_payload catalog dup_payload )
            ( vec_free [u] dup_payload )
            ( print_identity_v `load-duplicate-id` load_dup )
            ?? load_dup { T _ → = exit_code 7 F e → ?? e { DbBadFormat → {} _ → = exit_code 8 } }
            ( page_catalog_free catalog )
        }
    }

    : s dir `nurl_db_page_catalog_identity_test`
    ( cleanup_page_catalog_identity_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → {
            ( nurl_print `log-open ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ? == exit_code 0 { = exit_code 10 } {}
        }
        T log → {
            : ( Vec u ) bad_payload ( duplicate_identity_payload )
            : !i NurlDbErr append_r ( log_append_record log ( ndb_record_page_checkpoint ) 0 0 bad_payload )
            ( vec_free [u] bad_payload )
            ?? append_r {
                F e → {
                    ( nurl_print `append ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ? == exit_code 0 { = exit_code 15 } {}
                }
                T _ → {}
            }
            : !v NurlDbErr close_r ( log_close log )
            ?? close_r { F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ? == exit_code 0 { = exit_code 16 } {} } T _ → {} }
        }
    }
    : !VerifyReport NurlDbErr verify_home_r ( verify_home dir )
    ?? verify_home_r {
        T report → {
            ( nurl_print `verify-home-duplicate unexpected ` )
            ( nurl_print ( nurl_str_int . report database_count ) )
            ( nurl_print `\n` )
            ? == exit_code 0 { = exit_code 17 } {}
        }
        F e → {
            ( nurl_print `verify-home-duplicate ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e { DbBadFormat → {} _ → ? == exit_code 0 { = exit_code 18 } {} }
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_catalog_identity_dir dir )
    ^ exit_code
}
