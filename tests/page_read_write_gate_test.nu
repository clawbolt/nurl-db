$ `nurl-db/src/db.nu`

@ print_v_result s label !v NurlDbErr r → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ?? r {
        T _ → ( nurl_print `ok` )
        F e → ( nurl_print ( ndb_err_msg e ) )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : PageCache cache ( page_cache_new )

    : !v NurlDbErr r1 ( page_cache_reader_enter cache )
    ( print_v_result `reader1` r1 )
    : !v NurlDbErr r2 ( page_cache_reader_enter cache )
    ( print_v_result `reader2` r2 )
    ( nurl_print `readers ` )
    ( nurl_print ( nurl_str_int ( page_cache_reader_count cache ) ) )
    ( nurl_print `\n` )

    : !v NurlDbErr w_blocked ( page_cache_writer_enter cache )
    ( print_v_result `writer-with-readers` w_blocked )
    ( page_cache_reader_exit cache )
    ( page_cache_reader_exit cache )
    ( nurl_print `readers-after-exit ` )
    ( nurl_print ( nurl_str_int ( page_cache_reader_count cache ) ) )
    ( nurl_print `\n` )

    : !v NurlDbErr w1 ( page_cache_writer_enter cache )
    ( print_v_result `writer1` w1 )
    ( nurl_print `writer-active ` )
    ( nurl_print ? ( page_cache_writer_active cache ) `T` `F` )
    ( nurl_print `\n` )
    : !v NurlDbErr r_blocked ( page_cache_reader_enter cache )
    ( print_v_result `reader-with-writer` r_blocked )
    : !v NurlDbErr w2 ( page_cache_writer_enter cache )
    ( print_v_result `writer-with-writer` w2 )
    ( page_cache_writer_exit cache )
    ( nurl_print `writer-after-exit ` )
    ( nurl_print ? ( page_cache_writer_active cache ) `T` `F` )
    ( nurl_print `\n` )

    : !v NurlDbErr r3 ( page_cache_reader_enter cache )
    ( print_v_result `reader-after-writer` r3 )
    ( page_cache_reader_exit cache )

    ( page_cache_free cache )
    ^ 0
}
