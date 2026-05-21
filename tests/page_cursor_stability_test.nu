$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ curkey i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `c` )
    ( bytes_push_int key n )
    ^ key
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 160 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 6 {
                : ( Vec u ) key ( curkey i )
                : ( Vec u ) val ( curkey i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : !PageCursor NurlDbErr cur_r ( page_cursor_open tree )
            ?? cur_r {
                F e → { ( nurl_print `cursor ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T cur → {
                    : ( Vec u ) k9 ( curkey 9 )
                    : ( Vec u ) v9 ( curkey 9 )
                    : !v NurlDbErr put9 ( page_btree_put tree k9 v9 )
                    : !b NurlDbErr del0 ( page_btree_delete tree k9 )
                    ( vec_free [u] k9 )
                    ( vec_free [u] v9 )
                    ?? put9 { F e → { ( nurl_print `put9 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_cursor_free cur ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                    ?? del0 { F e → { ( nurl_print `del9 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_cursor_free cur ) ( page_btree_free tree ) ^ 1 } T _ → {} }

                    : ~ i count 0
                    : ~ b ok ( page_cursor_first cur )
                    ~ ok {
                        = count + count 1
                        = ok ( page_cursor_next cur )
                    }
                    ? != count 6 {
                        ( nurl_print `bad-snapshot-count\n` )
                        ( page_cursor_free cur )
                        ( page_btree_free tree )
                        ^ 1
                    } {}
                    ( page_cursor_free cur )
                }
            }
            ( nurl_print `cursor-stability-ok\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
