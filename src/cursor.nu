// nurl-db/src/cursor.nu — ordered cursor over a database's visible tree.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/env.nu`
$ `nurl-db/src/tree.nu`

: CursorState {
    Database db
    s env
    i index
    b valid
}

: Cursor { s ctl }

@ cursor_open Database db → Cursor {
    : *CursorState st # *CursorState ( nurl_alloc Z CursorState )
    = . st db db
    = . st env ( __database_env_ctl db )
    = . st index 0
    = . st valid F
    ( __env_cursor_opened . st env )
    ^ @ Cursor { # s st }
}

@ cursor_free Cursor c → v {
    : *CursorState st # *CursorState . c ctl
    ( __env_cursor_closed . st env )
    ( nurl_free . c ctl )
}

@ __cursor_tree Cursor c → ?Tree {
    : *CursorState st # *CursorState . c ctl
    ^ ( __database_tree . st db )
}

@ cursor_valid Cursor c → b {
    : *CursorState st # *CursorState . c ctl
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
    ? ! ( cursor_valid c ) { ^ @ ?( Vec u ) { F ( vec_new [u] ) } } {}
    : ?Tree tree_opt ( __cursor_tree c )
    ?? tree_opt {
        T tree → ^ ( tree_value_at tree . st index )
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}
