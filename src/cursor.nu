// nurl-db/src/cursor.nu — ordered cursor over a database's visible tree.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/env.nu`
$ `nurl-db/src/tree.nu`
$ `nurl-db/src/page_btree.nu`
$ `nurl-db/src/page_cursor.nu`

: CursorState {
    Database db
    s env
    i index
    b valid
    PageCursor page_cursor
    b page_cursor_live
}

: Cursor { s ctl }

@ cursor_open Database db → Cursor {
    : !Cursor NurlDbErr checked ( cursor_open_checked db )
    ?? checked {
        T cur → ^ cur
        F _ → {}
    }
    : *CursorState st # *CursorState ( nurl_alloc Z CursorState )
    = . st db db
    = . st env ( __database_env_ctl db )
    = . st index 0
    = . st valid F
    = . st page_cursor @ PageCursor { `0` }
    = . st page_cursor_live F
    ? ( __database_is_page_v2 db ) {
        : ?PageBtree tree_opt ( __database_page_tree db )
        ?? tree_opt {
            T tree → {
                : !PageCursor NurlDbErr cur_r ( page_cursor_open tree )
                ?? cur_r {
                    T pc → {
                        = . st page_cursor pc
                        = . st page_cursor_live T
                    }
                    F _ → {}
                }
            }
            F _ → {}
        }
    } {}
    ( __env_cursor_opened . st env )
    ^ @ Cursor { # s st }
}

@ cursor_open_checked Database db → !Cursor NurlDbErr {
    : *CursorState st # *CursorState ( nurl_alloc Z CursorState )
    = . st db db
    = . st env ( __database_env_ctl db )
    = . st index 0
    = . st valid F
    = . st page_cursor @ PageCursor { `0` }
    = . st page_cursor_live F
    ? ( __database_is_page_v2 db ) {
        : ?PageBtree tree_opt ( __database_page_tree db )
        ?? tree_opt {
            T tree → {
                : !PageCursor NurlDbErr cur_r ( page_cursor_open tree )
                ?? cur_r {
                    T pc → {
                        = . st page_cursor pc
                        = . st page_cursor_live T
                    }
                    F e → {
                        ( nurl_free # s st )
                        ^ @ !Cursor NurlDbErr { F e }
                    }
                }
            }
            F _ → {
                ( nurl_free # s st )
                ^ @ !Cursor NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
    } {}
    ( __env_cursor_opened . st env )
    ^ @ !Cursor NurlDbErr { T @ Cursor { # s st } }
}

@ cursor_free Cursor c → v {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        ( page_cursor_free . st page_cursor )
    } {}
    ( __env_cursor_closed . st env )
    ( nurl_free . c ctl )
}

@ __cursor_tree Cursor c → ?Tree {
    : *CursorState st # *CursorState . c ctl
    ^ ( __database_tree . st db )
}

@ cursor_valid Cursor c → b {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        ^ . st valid
    } {}
    ? ! . st valid { ^ F } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → ^ < . st index ( tree_len tree )
        F _ → {}
    }
    ^ F
}

@ cursor_first Cursor c → b {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        = . st valid ( page_cursor_first . st page_cursor )
        ^ . st valid
    } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → {
            ? > ( tree_len tree ) 0 {
                = . st index 0
                = . st valid T
                ^ T
            } {}
        }
        F _ → {}
    }
    = . st valid F
    ^ F
}

@ cursor_next Cursor c → b {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        = . st valid ( page_cursor_next . st page_cursor )
        ^ . st valid
    } {}
    ? ! ( cursor_valid c ) {
        = . st valid F
        ^ F
    } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → {
            : i next + . st index 1
            ? < next ( tree_len tree ) {
                = . st index next
                = . st valid T
                ^ T
            } {}
        }
        F _ → {}
    }
    = . st valid F
    ^ F
}

@ cursor_prev Cursor c → b {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        = . st valid ( page_cursor_prev . st page_cursor )
        ^ . st valid
    } {}
    ? ! ( cursor_valid c ) { ^ F } {}
    ? > . st index 0 {
        = . st index - . st index 1
        = . st valid T
        ^ T
    } {}
    = . st valid F
    ^ F
}

@ cursor_seek Cursor c ( Vec u ) key → b {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        = . st valid ( page_cursor_seek . st page_cursor key )
        ^ . st valid
    } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → {
            : i idx ( tree_lower_bound tree key )
            ? < idx ( tree_len tree ) {
                = . st index idx
                = . st valid T
                ^ T
            } {}
        }
        F _ → {}
    }
    = . st valid F
    ^ F
}

@ cursor_key Cursor c → ?( Vec u ) {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        ^ ( page_cursor_key . st page_cursor )
    } {}
    ? ! ( cursor_valid c ) { ^ @ ?( Vec u ) { F ( vec_new [u] ) } } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → ^ ( tree_key_at tree . st index )
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ cursor_value Cursor c → ?( Vec u ) {
    : *CursorState st # *CursorState . c ctl
    ? . st page_cursor_live {
        ^ ( page_cursor_value . st page_cursor )
    } {}
    ? ! ( cursor_valid c ) { ^ @ ?( Vec u ) { F ( vec_new [u] ) } } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → ^ ( tree_value_at tree . st index )
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}
