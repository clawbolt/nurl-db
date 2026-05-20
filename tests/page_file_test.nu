$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_dir s dir → v {
    : String p ( page_file_path dir )
    ? ( file_exists ( string_data p ) ) {
        : !v IoErr _ ( file_delete ( string_data p ) )
    } {}
    ( string_free p )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ print_page_file_page s label Page p → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ( nurl_print ( page_kind_name . p kind ) )
    ( nurl_print ` ` )
    ( nurl_print ( nurl_str_int . p page_id ) )
    ( nurl_print ` ` )
    : String s1 ( bytes_to_str . p payload )
    ( nurl_print ( string_data s1 ) )
    ( string_free s1 )
    ( nurl_print `\n` )
}

@ print_page_file_err s label NurlDbErr e → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ( nurl_print ( ndb_err_msg e ) )
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_file_test_env`
    : i page_size 128
    ( cleanup_page_dir dir )

    : !PageFile NurlDbErr opened ( page_file_open dir page_size )
    ?? opened {
        F e → { ( nurl_print `open err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T pf → {
            : ( Vec u ) a ( bytes_from_str `page-zero` )
            : ( Vec u ) b ( bytes_from_str `page-two` )
            : Page p0 @ Page { 0 ( page_kind_leaf ) 10 a }
            : Page p2 @ Page { 2 ( page_kind_internal ) 11 b }
            : !v NurlDbErr w0 ( page_file_write_page pf p0 )
            : !v NurlDbErr w2 ( page_file_write_page pf p2 )
            ?? w0 { T _ → ( nurl_print `write0 ok\n` ) F e → { ( nurl_print `write0 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            ?? w2 { T _ → ( nurl_print `write2 ok\n` ) F e → { ( nurl_print `write2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            : !v NurlDbErr sy ( page_file_sync pf )
            ?? sy { T _ → ( nurl_print `sync ok\n` ) F e → { ( nurl_print `sync ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            : !Page NurlDbErr r2 ( page_file_read_page pf 2 )
            ?? r2 {
                T p → { ( print_page_file_page `read2` p ) ( page_free p ) }
                F e → ( print_page_file_err `read2` e )
            }
            : !v NurlDbErr close_r ( page_file_close pf )
            ?? close_r { T _ → ( nurl_print `close ok\n` ) F e → { ( nurl_print `close ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            ( vec_free [u] a )
            ( vec_free [u] b )
        }
    }

    : !PageFile NurlDbErr reopened ( page_file_open dir page_size )
    ?? reopened {
        F e → { ( nurl_print `reopen err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T pf2 → {
            : !Page NurlDbErr r0 ( page_file_read_page pf2 0 )
            ?? r0 {
                T p → { ( print_page_file_page `reopen0` p ) ( page_free p ) }
                F e → ( print_page_file_err `reopen0` e )
            }
            : !v NurlDbErr tr ( page_file_truncate_pages pf2 1 )
            ?? tr { T _ → ( nurl_print `truncate ok\n` ) F e → { ( nurl_print `truncate ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            : !Page NurlDbErr gone ( page_file_read_page pf2 2 )
            ?? gone {
                T p → { ( nurl_print `after truncate unexpected ok\n` ) ( page_free p ) }
                F e → ( print_page_file_err `after truncate` e )
            }
            : !v NurlDbErr close2 ( page_file_close pf2 )
            ?? close2 { T _ → {} F _ → {} }
        }
    }

    : String path ( page_file_path dir )
    : !DurableFile IoErr raw_open ( durable_file_open ( string_data path ) `r+b` )
    ?? raw_open {
        T raw → {
            : ( Vec u ) wrong_payload ( bytes_from_str `wrong-slot` )
            : Page wrong @ Page { 9 ( page_kind_leaf ) 12 wrong_payload }
            : !( Vec u ) NurlDbErr wrong_bytes_r ( page_encode wrong page_size )
            ?? wrong_bytes_r {
                T wrong_bytes → {
                    : i off4 * page_size 4
                    : !v IoErr wr ( durable_file_write_at raw off4 wrong_bytes )
                    ?? wr { T _ → {} F _ → {} }
                    ( vec_free [u] wrong_bytes )
                }
                F _ → {}
            }
            ( vec_free [u] wrong_payload )
            : !v IoErr cl ( durable_file_close raw )
            ?? cl { T _ → {} F _ → {} }
        }
        F _ → {}
    }
    ( string_free path )

    : !PageFile NurlDbErr reopened2 ( page_file_open dir page_size )
    ?? reopened2 {
        T pf3 → {
            : !Page NurlDbErr mismatch ( page_file_read_page pf3 4 )
            ?? mismatch {
                T p → { ( nurl_print `slot mismatch unexpected ok\n` ) ( page_free p ) }
                F e → ( print_page_file_err `slot mismatch` e )
            }
            : !v NurlDbErr close3 ( page_file_close pf3 )
            ?? close3 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `reopen2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( cleanup_page_dir dir )
    ^ 0
}
