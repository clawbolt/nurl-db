$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ verify_key i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `s` )
    ( bytes_push_int key n )
    ^ key
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 10 {
                : ( Vec u ) key ( verify_key i )
                : ( Vec u ) val ( verify_key i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : !v NurlDbErr ok_r ( page_btree_verify tree )
            ?? ok_r {
                F e → { ( nurl_print `verify-good ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }

            : ( Vec PageBtreeChild ) bad_children ( vec_new [PageBtreeChild] )
            : ( Vec u ) z ( bytes_from_str `z` )
            : ( Vec u ) a ( bytes_from_str `a` )
            ( vec_push [PageBtreeChild] bad_children @ PageBtreeChild { 99 z } )
            ( vec_push [PageBtreeChild] bad_children @ PageBtreeChild { 100 a } )
            : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal bad_children 128 )
            ( __page_btree_children_free bad_children )
            ?? payload_r {
                F e → { ( nurl_print `encode-bad ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T payload → {
                    : Page bad_root @ Page { ( page_btree_root_page_id tree ) ( page_kind_internal ) 0 payload }
                    : !v NurlDbErr put_bad ( page_cache_insert_dirty ( page_btree_cache tree ) bad_root )
                    ( vec_free [u] payload )
                    ?? put_bad { F e → { ( nurl_print `put-bad ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                }
            }
            : !v NurlDbErr bad_r ( page_btree_verify tree )
            ?? bad_r {
                T _ → { ( nurl_print `verify-missed-corruption\n` ) ( page_btree_free tree ) ^ 1 }
                F _ → {}
            }
            ( nurl_print `structural-verify-ok\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
