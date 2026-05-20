// nurl-db/src/page_cursor.nu — ordered cursor over a v2 page btree snapshot.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_btree.nu`

: PageCursorState {
    PageBtree tree
    ( Vec PageBtreeEntry ) entries
    i index
    b valid
}

: PageCursor { s ctl }

@ page_cursor_open PageBtree tree → !PageCursor NurlDbErr {
    : PageCache cache ( page_btree_cache tree )
    : !v NurlDbErr read_r ( page_cache_reader_enter cache )
    ?? read_r {
        F e → ^ @ !PageCursor NurlDbErr { F e }
        T _ → {}
    }
    : !( Vec PageBtreeEntry ) NurlDbErr entries_r ( page_btree_entries_snapshot tree )
    ?? entries_r {
        F e → {
            ( page_cache_reader_exit cache )
            ^ @ !PageCursor NurlDbErr { F e }
        }
        T entries → {
            : *PageCursorState st # *PageCursorState ( nurl_alloc Z PageCursorState )
            = . st tree tree
            = . st entries entries
            = . st index 0
            = . st valid F
            ^ @ !PageCursor NurlDbErr { T @ PageCursor { # s st } }
        }
    }
}

@ page_cursor_free PageCursor cur → v {
    : *PageCursorState st # *PageCursorState . cur ctl
    : PageCache cache ( page_btree_cache . st tree )
    ( page_cache_reader_exit cache )
    ( __page_btree_entries_free . st entries )
    ( nurl_free . cur ctl )
}

@ page_cursor_first PageCursor cur → b {
    : *PageCursorState st # *PageCursorState . cur ctl
    ? > ( vec_len [PageBtreeEntry] . st entries ) 0 {
        = . st index 0
        = . st valid T
        ^ T
    } {}
    = . st valid F
    ^ F
}

@ page_cursor_next PageCursor cur → b {
    : *PageCursorState st # *PageCursorState . cur ctl
    ? ! . st valid { ^ ( page_cursor_first cur ) } {}
    : i next + . st index 1
    ? < next ( vec_len [PageBtreeEntry] . st entries ) {
        = . st index next
        = . st valid T
        ^ T
    } {}
    = . st valid F
    ^ F
}

@ page_cursor_prev PageCursor cur → b {
    : *PageCursorState st # *PageCursorState . cur ctl
    ? ! . st valid {
        : i n ( vec_len [PageBtreeEntry] . st entries )
        ? > n 0 {
            = . st index - n 1
            = . st valid T
            ^ T
        } {}
        ^ F
    } {}
    ? > . st index 0 {
        = . st index - . st index 1
        = . st valid T
        ^ T
    } {}
    = . st valid F
    ^ F
}

@ page_cursor_seek PageCursor cur ( Vec u ) key → b {
    : *PageCursorState st # *PageCursorState . cur ctl
    : i idx ( __page_btree_lower_bound . st entries key )
    ? < idx ( vec_len [PageBtreeEntry] . st entries ) {
        = . st index idx
        = . st valid T
        ^ T
    } {}
    = . st valid F
    ^ F
}

@ page_cursor_key PageCursor cur → ?( Vec u ) {
    : *PageCursorState st # *PageCursorState . cur ctl
    ? ! . st valid { ^ @ ?( Vec u ) { F ( vec_new [u] ) } } {}
    : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] . st entries . st index )
    ?? got {
        T e → ^ @ ?( Vec u ) { T ( __page_bytes_clone . e key ) }
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ page_cursor_value PageCursor cur → ?( Vec u ) {
    : *PageCursorState st # *PageCursorState . cur ctl
    ? ! . st valid { ^ @ ?( Vec u ) { F ( vec_new [u] ) } } {}
    : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] . st entries . st index )
    ?? got {
        T e → ^ @ ?( Vec u ) { T ( __page_bytes_clone . e value ) }
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}
