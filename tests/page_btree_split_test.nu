$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_get_str s label PageBtree tree ( Vec u ) key → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( page_btree_get tree key )
    ?? got {
        T v → {
            : String s1 ( bytes_to_str v )
            ( nurl_print ( string_data s1 ) )
            ( string_free s1 )
            ( vec_free [u] v )
        }
        F v → {
            ( vec_free [u] v )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ main → i {
    : !PageBtree NurlDbErr t1_r ( page_btree_new 192 )
    : !PageBtree NurlDbErr t2_r ( page_btree_new 192 )
    ?? t1_r {
        F e → { ( nurl_print `t1-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T t1 → {
            ?? t2_r {
                F e → { ( nurl_print `t2-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
                T t2 → {
                    : ( Vec u ) k0 ( bytes_from_str `k0` )
                    : ( Vec u ) k1 ( bytes_from_str `k1` )
                    : ( Vec u ) k2 ( bytes_from_str `k2` )
                    : ( Vec u ) k3 ( bytes_from_str `k3` )
                    : ( Vec u ) k4 ( bytes_from_str `k4` )
                    : ( Vec u ) va ( bytes_from_str `a` )
                    : ( Vec u ) vb ( bytes_from_str `b` )
                    : ( Vec u ) vc ( bytes_from_str `c` )
                    : ( Vec u ) vd ( bytes_from_str `d` )
                    : ( Vec u ) ve ( bytes_from_str `e` )
                    : !v NurlDbErr p0 ( page_btree_put t1 k0 va )
                    : !v NurlDbErr p1 ( page_btree_put t1 k1 vb )
                    : !v NurlDbErr p2 ( page_btree_put t1 k2 vc )
                    : !v NurlDbErr p3 ( page_btree_put t1 k3 vd )
                    : !v NurlDbErr p4 ( page_btree_put t1 k4 ve )
                    ?? p0 { T _ → {} F _ → {} }
                    ?? p1 { T _ → {} F _ → {} }
                    ?? p2 { T _ → {} F _ → {} }
                    ?? p3 { T _ → {} F _ → {} }
                    ?? p4 { T _ → {} F _ → {} }

                    ( nurl_print `split-root ` )
                    ( nurl_print ( page_kind_name ( page_btree_root_kind t1 ) ) )
                    ( nurl_print ` pages ` )
                    ( nurl_print ( nurl_str_int ( page_btree_page_count t1 ) ) )
                    ( nurl_print ` count ` )
                    ( nurl_print ( nurl_str_int ( page_btree_count t1 ) ) )
                    ( nurl_print `\n` )
                    ( print_get_str `get-k0` t1 k0 )
                    ( print_get_str `get-k4` t1 k4 )

                    : !v NurlDbErr t2p ( page_btree_put t2 k2 ve )
                    ?? t2p { T _ → {} F _ → {} }
                    ( print_get_str `db1-k2` t1 k2 )
                    ( print_get_str `db2-k2` t2 k2 )

                    ( vec_free [u] k0 )
                    ( vec_free [u] k1 )
                    ( vec_free [u] k2 )
                    ( vec_free [u] k3 )
                    ( vec_free [u] k4 )
                    ( vec_free [u] va )
                    ( vec_free [u] vb )
                    ( vec_free [u] vc )
                    ( vec_free [u] vd )
                    ( vec_free [u] ve )
                    ( page_btree_free t1 )
                    ( page_btree_free t2 )
                }
            }
        }
    }
    ^ 0
}
