$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ redist_key i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `rd` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ redist_val i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `value` )
    ( bytes_push_int val n )
    ^ val
}

@ redist_fail s label PageBtree tree → i {
    ( nurl_print label )
    ( nurl_print `\n` )
    ( page_btree_free tree )
    ^ 1
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 24 {
                : ( Vec u ) key ( redist_key i )
                : ( Vec u ) val ( redist_val i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            ? < ( page_btree_height tree ) 3 { ^ ( redist_fail `height-too-small` tree ) } {}
            : i max_before ( page_btree_max_leaf_entries tree )
            : i retired_before ( page_btree_retired_page_count tree )
            : ( Vec u ) delete_key ( redist_key 13 )
            : !b NurlDbErr del_r ( page_btree_delete tree delete_key )
            ( vec_free [u] delete_key )
            ?? del_r {
                F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ^ ( redist_fail `delete-missing` tree ) }
            }
            : i retired_after ( page_btree_retired_page_count tree )
            : i retired_delta - retired_after retired_before
            : i max_after ( page_btree_max_leaf_entries tree )
            ? < retired_delta 5 {
                ( nurl_print `redistribute-retired-too-small ` )
                ( nurl_print ( nurl_str_int retired_delta ) )
                ( nurl_print `\n` )
                ( page_btree_free tree )
                ^ 1
            } {}
            ? > max_after max_before {
                ( nurl_print `redistribute-max-grew ` )
                ( nurl_print ( nurl_str_int max_before ) )
                ( nurl_print `->` )
                ( nurl_print ( nurl_str_int max_after ) )
                ( nurl_print `\n` )
                ( page_btree_free tree )
                ^ 1
            } {}
            ? != ( page_btree_count tree ) 23 { ^ ( redist_fail `redistribute-count` tree ) } {}
            : ( Vec u ) keep_key ( redist_key 14 )
            : ?( Vec u ) got_keep ( page_btree_get tree keep_key )
            ( vec_free [u] keep_key )
            ?? got_keep {
                T value → ( vec_free [u] value )
                F value → { ( vec_free [u] value ) ^ ( redist_fail `neighbor-missing` tree ) }
            }
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ( nurl_print `leaf-redistribute retired ` )
            ( nurl_print ( nurl_str_int retired_delta ) )
            ( nurl_print ` max ` )
            ( nurl_print ( nurl_str_int max_before ) )
            ( nurl_print `->` )
            ( nurl_print ( nurl_str_int max_after ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
