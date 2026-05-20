$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_page_cursor_at s label PageCursor cur → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) key_r ( page_cursor_key cur )
    : ?( Vec u ) val_r ( page_cursor_value cur )
    ?? key_r {
        T key → {
            : String ks ( bytes_to_str key )
            ( nurl_print ( string_data ks ) )
            ( nurl_print `=` )
            ( string_free ks )
            ( vec_free [u] key )
        }
        F key → {
            ( vec_free [u] key )
            ( nurl_print `none` )
        }
    }
    ?? val_r {
        T val → {
            : String vs ( bytes_to_str val )
            ( nurl_print ( string_data vs ) )
            ( string_free vs )
            ( vec_free [u] val )
        }
        F val → ( vec_free [u] val )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 192 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ( Vec u ) a ( bytes_from_str `a` )
            : ( Vec u ) aa ( bytes_from_str `aa` )
            : ( Vec u ) b ( bytes_from_str `b` )
            : ( Vec u ) c ( bytes_from_str `c` )
            : ( Vec u ) v1 ( bytes_from_str `1` )
            : ( Vec u ) v2 ( bytes_from_str `2` )
            : ( Vec u ) v3 ( bytes_from_str `3` )
            : ( Vec u ) v4 ( bytes_from_str `4` )
            : !v NurlDbErr p1 ( page_btree_put tree b v3 )
            : !v NurlDbErr p2 ( page_btree_put tree a v1 )
            : !v NurlDbErr p3 ( page_btree_put tree c v4 )
            : !v NurlDbErr p4 ( page_btree_put tree aa v2 )
            ?? p1 { T _ → {} F _ → {} }
            ?? p2 { T _ → {} F _ → {} }
            ?? p3 { T _ → {} F _ → {} }
            ?? p4 { T _ → {} F _ → {} }

            : !PageCursor NurlDbErr cur_r ( page_cursor_open tree )
            ?? cur_r {
                F e → { ( nurl_print `cursor-open ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
                T cur → {
                    ( nurl_print `first ` )
                    ( nurl_print ? ( page_cursor_first cur ) `T` `F` )
                    ( nurl_print `\n` )
                    ( print_page_cursor_at `at-first` cur )
                    ( nurl_print `next ` )
                    ( nurl_print ? ( page_cursor_next cur ) `T` `F` )
                    ( nurl_print `\n` )
                    ( print_page_cursor_at `at-next` cur )
                    ( nurl_print `seek-b ` )
                    ( nurl_print ? ( page_cursor_seek cur b ) `T` `F` )
                    ( nurl_print `\n` )
                    ( print_page_cursor_at `at-b` cur )
                    ( nurl_print `prev ` )
                    ( nurl_print ? ( page_cursor_prev cur ) `T` `F` )
                    ( nurl_print `\n` )
                    ( print_page_cursor_at `at-prev` cur )
                    ( nurl_print `seek-z ` )
                    : ( Vec u ) z ( bytes_from_str `z` )
                    ( nurl_print ? ( page_cursor_seek cur z ) `T` `F` )
                    ( nurl_print `\n` )
                    ( vec_free [u] z )
                    ( page_cursor_free cur )
                }
            }

            ( vec_free [u] a )
            ( vec_free [u] aa )
            ( vec_free [u] b )
            ( vec_free [u] c )
            ( vec_free [u] v1 )
            ( vec_free [u] v2 )
            ( vec_free [u] v3 )
            ( vec_free [u] v4 )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
