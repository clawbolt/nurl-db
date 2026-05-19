// nurl-db/src/tree.nu — sorted in-memory byte-key index.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`

: TreeEntry {
    ( Vec u ) key
    ( Vec u ) value
}

: TreeState {
    ( Vec TreeEntry ) entries
}

: Tree { s ctl }

@ bytes_cmp_lex ( Vec u ) a ( Vec u ) b → i {
    : i an ( vec_len [u] a )
    : i bn ( vec_len [u] b )
    : i n ? < an bn an bn
    : *u ap ( vec_data [u] a )
    : *u bp ( vec_data [u] b )
    : ~ i k 0
    ~ < k n {
        : i av # i . ap k
        : i bv # i . bp k
        ? < av bv { ^ -1 } {}
        ? > av bv { ^ 1 } {}
        = k + k 1
    }
    ? < an bn { ^ -1 } {}
    ? > an bn { ^ 1 } {}
    ^ 0
}

@ bytes_clone ( Vec u ) src → ( Vec u ) {
    : i n ( vec_len [u] src )
    : ( Vec u ) out ( vec_with_cap [u] n )
    ( vec_extend [u] out src )
    ^ out
}

@ tree_entry_free TreeEntry e → v {
    ( vec_free [u] . e key )
    ( vec_free [u] . e value )
}

@ tree_new → Tree {
    : *TreeState st # *TreeState ( nurl_alloc Z TreeState )
    = . st entries ( vec_new [TreeEntry] )
    ^ @ Tree { # s st }
}

@ tree_free Tree tree → v {
    : *TreeState st # *TreeState . tree ctl
    ( vec_free_with [TreeEntry] . st entries \ TreeEntry e → v { ( tree_entry_free e ) } )
    ( nurl_free . tree ctl )
}

@ tree_len Tree tree → i {
    : *TreeState st # *TreeState . tree ctl
    ^ ( vec_len [TreeEntry] . st entries )
}

@ tree_lower_bound Tree tree ( Vec u ) key → i {
    : *TreeState st # *TreeState . tree ctl
    : i n ( vec_len [TreeEntry] . st entries )
    : ~ i k 0
    ~ < k n {
        : ?TreeEntry got ( vec_get [TreeEntry] . st entries k )
        ?? got {
            T e → {
                ? >= ( bytes_cmp_lex . e key key ) 0 { ^ k } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ n
}

@ tree_find Tree tree ( Vec u ) key → ?i {
    : *TreeState st # *TreeState . tree ctl
    : i idx ( tree_lower_bound tree key )
    ? >= idx ( vec_len [TreeEntry] . st entries ) { ^ @ ?i { F 0 } } {}
    : ?TreeEntry got ( vec_get [TreeEntry] . st entries idx )
    ?? got {
        T e → {
            ? == ( bytes_cmp_lex . e key key ) 0 { ^ @ ?i { T idx } } {}
        }
        F _ → {}
    }
    ^ @ ?i { F 0 }
}

@ tree_put Tree tree ( Vec u ) key ( Vec u ) value → v {
    : *TreeState st # *TreeState . tree ctl
    : i idx ( tree_lower_bound tree key )
    : b replace F
    ? < idx ( vec_len [TreeEntry] . st entries ) {
        : ?TreeEntry got ( vec_get [TreeEntry] . st entries idx )
        ?? got {
            T e → ? == ( bytes_cmp_lex . e key key ) 0 { = replace T } {}
            F _ → {}
        }
    } {}
    ? replace {
        : ?TreeEntry old ( vec_remove [TreeEntry] . st entries idx )
        ?? old { T e → ( tree_entry_free e ) F _ → {} }
    } {}
    : TreeEntry fresh @ TreeEntry { ( bytes_clone key ) ( bytes_clone value ) }
    : b _ ( vec_insert [TreeEntry] . st entries idx fresh )
}

@ tree_delete Tree tree ( Vec u ) key → b {
    : *TreeState st # *TreeState . tree ctl
    : ?i idx_opt ( tree_find tree key )
    ?? idx_opt {
        T idx → {
            : ?TreeEntry old ( vec_remove [TreeEntry] . st entries idx )
            ?? old {
                T e → {
                    ( tree_entry_free e )
                    ^ T
                }
                F _ → {}
            }
        }
        F _ → {}
    }
    ^ F
}

@ tree_get Tree tree ( Vec u ) key → ?( Vec u ) {
    : *TreeState st # *TreeState . tree ctl
    : ?i idx_opt ( tree_find tree key )
    ?? idx_opt {
        T idx → {
            : ?TreeEntry got ( vec_get [TreeEntry] . st entries idx )
            ?? got {
                T e → ^ @ ?( Vec u ) { T ( bytes_clone . e value ) }
                F _ → {}
            }
        }
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ tree_key_at Tree tree i idx → ?( Vec u ) {
    : *TreeState st # *TreeState . tree ctl
    : ?TreeEntry got ( vec_get [TreeEntry] . st entries idx )
    ?? got {
        T e → ^ @ ?( Vec u ) { T ( bytes_clone . e key ) }
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ tree_value_at Tree tree i idx → ?( Vec u ) {
    : *TreeState st # *TreeState . tree ctl
    : ?TreeEntry got ( vec_get [TreeEntry] . st entries idx )
    ?? got {
        T e → ^ @ ?( Vec u ) { T ( bytes_clone . e value ) }
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}
