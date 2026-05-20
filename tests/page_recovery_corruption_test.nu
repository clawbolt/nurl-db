$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_corruption_dir s dir → v {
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

@ write_rootmap_fixture s dir → i {
    : ~ i root_id 0
    : EnvConfig cfg ( env_config_default dir )
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F _ → {}
        T log → {
            : !PageCatalog NurlDbErr cat_r ( page_catalog_new 192 )
            ?? cat_r {
                F _ → {}
                T catalog → {
                    : !v NurlDbErr ensured ( page_catalog_ensure_db catalog 1 `main` )
                    ?? ensured { T _ → {} F _ → {} }
                    : ( Vec u ) key ( bytes_from_str `a` )
                    : ( Vec u ) value ( bytes_from_str `one` )
                    : !v NurlDbErr put_r ( page_catalog_put catalog 1 key value )
                    ?? put_r { T _ → {} F _ → {} }
                    : ?PageBtree tree_opt ( page_catalog_tree catalog 1 )
                    ?? tree_opt {
                        T tree → = root_id ( page_btree_root_page_id tree )
                        F _ → {}
                    }
                    : !i NurlDbErr cp ( page_catalog_checkpoint_home catalog log dir )
                    ?? cp { T _ → {} F _ → {} }
                    ( vec_free [u] key )
                    ( vec_free [u] value )
                    ( page_catalog_free catalog )
                }
            }
            : !v NurlDbErr _ ( log_close log )
        }
    }
    ( env_config_free cfg )
    ^ root_id
}

@ corrupt_root_page_magic s dir i root_id → v {
    : String path ( page_file_path dir )
    : !( Vec u ) IoErr bytes_r ( read_file_bytes ( string_data path ) )
    ?? bytes_r {
        F _ → {}
        T bytes → {
            : i off * root_id 192
            ? > ( vec_len [u] bytes ) off {
                ( vec_set [u] bytes off # u 88 )
                : !v IoErr _ ( write_file_bytes ( string_data path ) bytes )
            } {}
            ( vec_free [u] bytes )
        }
    }
    ( string_free path )
}

@ main → i {
    : s dir `nurl_db_page_recovery_corruption_test`
    ( cleanup_page_corruption_dir dir )
    : i root_id ( write_rootmap_fixture dir )
    ( corrupt_root_page_magic dir root_id )
    : ~ i exit_code 0
    : !PageCatalog NurlDbErr recovered_r ( page_recover_home dir 192 )
    ?? recovered_r {
        T catalog → {
            ( nurl_print `corrupt-root unexpected-ok\n` )
            ( page_catalog_free catalog )
            = exit_code 1
        }
        F e → {
            ( nurl_print `corrupt-root ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ?? e {
                DbBadMagic → {}
                DbChecksumMismatch → {}
                _ → = exit_code 2
            }
        }
    }
    ( cleanup_page_corruption_dir dir )
    ^ exit_code
}
