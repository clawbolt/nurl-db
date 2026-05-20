$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_bytes s label ( Vec u ) bytes → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : String s1 ( bytes_to_str bytes )
    ( nurl_print ( string_data s1 ) )
    ( string_free s1 )
    ( nurl_print `\n` )
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 192 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ( Vec u ) empty ( bytes_from_str `` )
            : ( Vec u ) a ( bytes_from_str `a` )
            : ( Vec u ) aa ( bytes_from_str `aa` )
            : ( Vec u ) b ( bytes_from_str `b` )
            : ( Vec u ) v0 ( bytes_from_str `empty` )
            : ( Vec u ) v1 ( bytes_from_str `one` )
            : ( Vec u ) v2 ( bytes_from_str `two` )
            : ( Vec u ) v3 ( bytes_from_str `three` )
            : ( Vec u ) v4 ( bytes_from_str `updated` )

            : !v NurlDbErr p0 ( page_btree_put tree b v2 )
            : !v NurlDbErr p1 ( page_btree_put tree a v1 )
            : !v NurlDbErr p2 ( page_btree_put tree aa v3 )
            : !v NurlDbErr p3 ( page_btree_put tree empty v0 )
            ?? p0 { T _ → {} F e → { ( nurl_print `put0 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            ?? p1 { T _ → {} F e → { ( nurl_print `put1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            ?? p2 { T _ → {} F e → { ( nurl_print `put2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
            ?? p3 { T _ → {} F e → { ( nurl_print `put3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }

            ( nurl_print `count ` )
            ( nurl_print ( nurl_str_int ( page_btree_count tree ) ) )
            ( nurl_print ` root ` )
            ( nurl_print ( page_kind_name ( page_btree_root_kind tree ) ) )
            ( nurl_print ` pages ` )
            ( nurl_print ( nurl_str_int ( page_btree_page_count tree ) ) )
            ( nurl_print `\n` )

            : ?( Vec u ) got_empty ( page_btree_get tree empty )
            ?? got_empty {
                T bytes → { ( print_bytes `get-empty` bytes ) ( vec_free [u] bytes ) }
                F bytes → { ( vec_free [u] bytes ) ( nurl_print `get-empty none\n` ) }
            }
            : ?( Vec u ) got_b ( page_btree_get tree b )
            ?? got_b {
                T bytes → { ( print_bytes `get-b` bytes ) ( vec_free [u] bytes ) }
                F bytes → { ( vec_free [u] bytes ) ( nurl_print `get-b none\n` ) }
            }
            : !v NurlDbErr upd ( page_btree_put tree b v4 )
            ?? upd { T _ → {} F _ → {} }
            : ?( Vec u ) got_b2 ( page_btree_get tree b )
            ?? got_b2 {
                T bytes → { ( print_bytes `get-b-updated` bytes ) ( vec_free [u] bytes ) }
                F bytes → { ( vec_free [u] bytes ) ( nurl_print `get-b-updated none\n` ) }
            }
            : !b NurlDbErr del ( page_btree_delete tree a )
            ( nurl_print `delete-a ` )
            ?? del { T _ → ( nurl_print `ok` ) F e → ( nurl_print ( ndb_err_msg e ) ) }
            ( nurl_print ` count ` )
            ( nurl_print ( nurl_str_int ( page_btree_count tree ) ) )
            ( nurl_print `\n` )
            : ?( Vec u ) got_a2 ( page_btree_get tree a )
            ?? got_a2 {
                T bytes → { ( print_bytes `get-a-after-delete` bytes ) ( vec_free [u] bytes ) }
                F bytes → { ( vec_free [u] bytes ) ( nurl_print `get-a-after-delete none\n` ) }
            }

            ( vec_free [u] empty )
            ( vec_free [u] a )
            ( vec_free [u] aa )
            ( vec_free [u] b )
            ( vec_free [u] v0 )
            ( vec_free [u] v1 )
            ( vec_free [u] v2 )
            ( vec_free [u] v3 )
            ( vec_free [u] v4 )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
