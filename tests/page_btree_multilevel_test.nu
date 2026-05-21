$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ multikey i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `k` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ multival i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `v` )
    ( bytes_push_int val n )
    ^ val
}

@ expect_multi b ok s label → i {
    ? ok { ^ 0 } {}
    ( nurl_print `FAIL ` )
    ( nurl_print label )
    ( nurl_print `\n` )
    ^ 1
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 24 {
                : ( Vec u ) key ( multikey i )
                : ( Vec u ) val ( multival i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r {
                    F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                    T _ → {}
                }
                = i + i 1
            }

            ? != ( expect_multi >= ( page_btree_height tree ) 3 `height>=3` ) 0 { ( page_btree_free tree ) ^ 1 } {}
            ? != ( expect_multi == ( page_btree_count tree ) 24 `count` ) 0 { ( page_btree_free tree ) ^ 1 } {}
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }

            : ( Vec u ) k0 ( multikey 0 )
            : ( Vec u ) k23 ( multikey 23 )
            : ?( Vec u ) g0 ( page_btree_get tree k0 )
            : ?( Vec u ) g23 ( page_btree_get tree k23 )
            ?? g0 {
                T v → ( vec_free [u] v )
                F v → { ( vec_free [u] v ) ( vec_free [u] k0 ) ( vec_free [u] k23 ) ( page_btree_free tree ) ^ 1 }
            }
            ?? g23 {
                T v → ( vec_free [u] v )
                F v → { ( vec_free [u] v ) ( vec_free [u] k0 ) ( vec_free [u] k23 ) ( page_btree_free tree ) ^ 1 }
            }
            ( vec_free [u] k0 )
            ( vec_free [u] k23 )
            ( nurl_print `multilevel-ok\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
