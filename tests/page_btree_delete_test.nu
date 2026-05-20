$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ delkey i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `d` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ delval i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `value` )
    ( bytes_push_int val n )
    ^ val
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 18 {
                : ( Vec u ) key ( delkey i )
                : ( Vec u ) val ( delval i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : ( Vec u ) k00 ( delkey 0 )
            : ( Vec u ) k07 ( delkey 7 )
            : ( Vec u ) k17 ( delkey 17 )
            : !b NurlDbErr d0 ( page_btree_delete tree k00 )
            : !b NurlDbErr d7 ( page_btree_delete tree k07 )
            : !b NurlDbErr d17 ( page_btree_delete tree k17 )
            ?? d0 { F e → { ( nurl_print `delete0 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T ok → ? ok {} { ( page_btree_free tree ) ^ 1 } }
            ?? d7 { F e → { ( nurl_print `delete7 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T ok → ? ok {} { ( page_btree_free tree ) ^ 1 } }
            ?? d17 { F e → { ( nurl_print `delete17 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T ok → ? ok {} { ( page_btree_free tree ) ^ 1 } }
            ( vec_free [u] k00 )
            ( vec_free [u] k07 )
            ( vec_free [u] k17 )

            ? != ( page_btree_count tree ) 15 { ( nurl_print `bad-count\n` ) ( page_btree_free tree ) ^ 1 } {}
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            : ( Vec u ) k08 ( delkey 8 )
            : ?( Vec u ) g08 ( page_btree_get tree k08 )
            ?? g08 {
                T v → ( vec_free [u] v )
                F v → { ( vec_free [u] v ) ( vec_free [u] k08 ) ( page_btree_free tree ) ^ 1 }
            }
            ( vec_free [u] k08 )
            ( nurl_print `delete-structure-ok\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
