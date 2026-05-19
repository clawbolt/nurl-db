// nurl-db/src/bind.nu — convenience bindings over the raw Vec[u] API.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/env.nu`

@ ndb_bind_str s raw → ( Vec u ) {
    ^ ( bytes_from_str raw )
}

@ ndb_bind_int i n → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] 8 )
    ( bytes_push_u64_be out # u64 n )
    ^ out
}

@ ndb_unbind_int ( Vec u ) bytes → ?i {
    ? != ( vec_len [u] bytes ) 8 { ^ @ ?i { F 0 } } {}
    : ?u64 got ( bytes_read_u64_be bytes 0 )
    ?? got {
        T n → ^ @ ?i { T # i n }
        F _ → ^ @ ?i { F 0 }
    }
}

@ database_put_str Database db s key s value → !v NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_str key )
    : ( Vec u ) vb ( ndb_bind_str value )
    : !v NurlDbErr r ( database_put db kb vb )
    ( vec_free [u] kb )
    ( vec_free [u] vb )
    ^ r
}

@ database_get_str Database db s key → ?String {
    : ( Vec u ) kb ( ndb_bind_str key )
    : ?( Vec u ) got ( database_get db kb )
    ( vec_free [u] kb )
    ?? got {
        T bytes → {
            : String out ( bytes_to_str bytes )
            ( vec_free [u] bytes )
            ^ @ ?String { T out }
        }
        F empty → {
            ( vec_free [u] empty )
            ^ @ ?String { F ( string_new ) }
        }
    }
}

@ database_delete_str Database db s key → !b NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_str key )
    : !b NurlDbErr r ( database_delete db kb )
    ( vec_free [u] kb )
    ^ r
}

@ transaction_put_str Transaction tx Database db s key s value → !v NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_str key )
    : ( Vec u ) vb ( ndb_bind_str value )
    : !v NurlDbErr r ( transaction_put tx db kb vb )
    ( vec_free [u] kb )
    ( vec_free [u] vb )
    ^ r
}

@ transaction_get_str Transaction tx Database db s key → ?String {
    : ( Vec u ) kb ( ndb_bind_str key )
    : ?( Vec u ) got ( transaction_get tx db kb )
    ( vec_free [u] kb )
    ?? got {
        T bytes → {
            : String out ( bytes_to_str bytes )
            ( vec_free [u] bytes )
            ^ @ ?String { T out }
        }
        F empty → {
            ( vec_free [u] empty )
            ^ @ ?String { F ( string_new ) }
        }
    }
}

@ transaction_delete_str Transaction tx Database db s key → !v NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_str key )
    : !v NurlDbErr r ( transaction_delete tx db kb )
    ( vec_free [u] kb )
    ^ r
}

@ database_put_int Database db i key i value → !v NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_int key )
    : ( Vec u ) vb ( ndb_bind_int value )
    : !v NurlDbErr r ( database_put db kb vb )
    ( vec_free [u] kb )
    ( vec_free [u] vb )
    ^ r
}

@ database_get_int Database db i key → ?i {
    : ( Vec u ) kb ( ndb_bind_int key )
    : ?( Vec u ) got ( database_get db kb )
    ( vec_free [u] kb )
    ?? got {
        T bytes → {
            : ?i out ( ndb_unbind_int bytes )
            ( vec_free [u] bytes )
            ^ out
        }
        F empty → {
            ( vec_free [u] empty )
            ^ @ ?i { F 0 }
        }
    }
}

@ database_delete_int Database db i key → !b NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_int key )
    : !b NurlDbErr r ( database_delete db kb )
    ( vec_free [u] kb )
    ^ r
}

@ transaction_put_int Transaction tx Database db i key i value → !v NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_int key )
    : ( Vec u ) vb ( ndb_bind_int value )
    : !v NurlDbErr r ( transaction_put tx db kb vb )
    ( vec_free [u] kb )
    ( vec_free [u] vb )
    ^ r
}

@ transaction_get_int Transaction tx Database db i key → ?i {
    : ( Vec u ) kb ( ndb_bind_int key )
    : ?( Vec u ) got ( transaction_get tx db kb )
    ( vec_free [u] kb )
    ?? got {
        T bytes → {
            : ?i out ( ndb_unbind_int bytes )
            ( vec_free [u] bytes )
            ^ out
        }
        F empty → {
            ( vec_free [u] empty )
            ^ @ ?i { F 0 }
        }
    }
}

@ transaction_delete_int Transaction tx Database db i key → !v NurlDbErr {
    : ( Vec u ) kb ( ndb_bind_int key )
    : !v NurlDbErr r ( transaction_delete tx db kb )
    ( vec_free [u] kb )
    ^ r
}
