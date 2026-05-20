$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_page_v2_basic s dir → v {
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

@ main → i {
    : s dir `page-v2-basic-example.ndb.env`
    ( cleanup_page_v2_basic dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → { ( nurl_print `open failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    : !v NurlDbErr put_r ( database_put_str db `hello` `page-v2` )
                    ?? put_r { T _ → {} F _ → {} }
                    : ?String got ( database_get_str db `hello` )
                    ?? got {
                        T value → {
                            ( nurl_print `page-v2 hello=` )
                            ( nurl_print ( string_data value ) )
                            ( nurl_print `\n` )
                            ( string_free value )
                        }
                        F empty → {
                            ( string_free empty )
                            ( nurl_print `page-v2 hello=none\n` )
                        }
                    }
                    ( database_free db )
                }
                F e → { ( nurl_print `database failed: ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }
    ( env_config_free cfg )
    ( cleanup_page_v2_basic dir )
    ^ 0
}
