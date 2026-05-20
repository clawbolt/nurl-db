$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_page_cache_dir s dir → v {
    : String p ( page_file_path dir )
    ? ( file_exists ( string_data p ) ) {
        : !v IoErr _ ( file_delete ( string_data p ) )
    } {}
    ( string_free p )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ print_i_result s label !i NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T n → ( nurl_print ( nurl_str_int n ) )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : s dir `nurl_db_page_cache_test_env`
    : i page_size 128
    ( cleanup_page_cache_dir dir )

    : PageCache cache ( page_cache_new )
    : ( Vec u ) p0_payload ( bytes_from_str `clean-zero` )
    : ( Vec u ) p1_payload ( bytes_from_str `dirty-one` )
    : Page p0 @ Page { 0 ( page_kind_leaf ) 1 p0_payload }
    : Page p1 @ Page { 1 ( page_kind_leaf ) 2 p1_payload }
    : !v NurlDbErr ins0 ( page_cache_insert_clean cache p0 )
    : !v NurlDbErr ins1 ( page_cache_insert_dirty cache p1 )
    ?? ins0 { T _ → {} F _ → {} }
    ?? ins1 { T _ → {} F _ → {} }
    ( nurl_print `cache len ` )
    ( nurl_print ( nurl_str_int ( page_cache_len cache ) ) )
    ( nurl_print ` dirty ` )
    ( nurl_print ( nurl_str_int ( page_cache_dirty_count cache ) ) )
    ( nurl_print `\n` )

    : !v NurlDbErr pin_r ( page_cache_pin cache 0 )
    ?? pin_r { T _ → {} F _ → {} }
    ( nurl_print `pin0 ` )
    ( nurl_print ( nurl_str_int ( page_cache_pin_count cache 0 ) ) )
    ( nurl_print `\n` )
    : !v NurlDbErr unpin_r ( page_cache_unpin cache 0 )
    ?? unpin_r { T _ → {} F _ → {} }

    : !PageFile NurlDbErr opened ( page_file_open dir page_size )
    ?? opened {
        F e → { ( nurl_print `open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T pf → {
            : !i NurlDbErr flushed ( page_cache_flush_dirty cache pf )
            ( print_i_result `flushed` flushed )
            ( nurl_print `dirty-after ` )
            ( nurl_print ( nurl_str_int ( page_cache_dirty_count cache ) ) )
            ( nurl_print `\n` )
            : !Page NurlDbErr read1 ( page_file_read_page pf 1 )
            ?? read1 {
                T page → {
                    : String s1 ( bytes_to_str . page payload )
                    ( nurl_print `read1 ` )
                    ( nurl_print ( string_data s1 ) )
                    ( nurl_print `\n` )
                    ( string_free s1 )
                    ( page_free page )
                }
                F e → { ( nurl_print `read1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !v NurlDbErr close_r ( page_file_close pf )
            ?? close_r { T _ → {} F _ → {} }
        }
    }

    : ( Vec u ) big ( vec_with_cap [u] 80 )
    : ~ i k 0
    ~ < k 80 {
        ( vec_push [u] big # u 3 )
        = k + k 1
    }
    : Page big_page @ Page { 5 ( page_kind_leaf ) 3 big }
    : !v NurlDbErr big_ins ( page_cache_insert_dirty cache big_page )
    ?? big_ins { T _ → {} F _ → {} }
    : !PageFile NurlDbErr opened_small ( page_file_open dir 64 )
    ?? opened_small {
        T pf2 → {
            : !i NurlDbErr failed_flush ( page_cache_flush_dirty cache pf2 )
            ( print_i_result `failed-flush` failed_flush )
            ( nurl_print `dirty-after-fail ` )
            ( nurl_print ( nurl_str_int ( page_cache_dirty_count cache ) ) )
            ( nurl_print `\n` )
            : !v NurlDbErr close2 ( page_file_close pf2 )
            ?? close2 { T _ → {} F _ → {} }
        }
        F e → { ( nurl_print `open-small ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( page_cache_free cache )
    ( vec_free [u] p0_payload )
    ( vec_free [u] p1_payload )
    ( vec_free [u] big )
    ( cleanup_page_cache_dir dir )
    ^ 0
}
