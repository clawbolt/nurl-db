$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ merge_key i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `lm` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ merge_val i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `v` )
    ( bytes_push_int val n )
    ^ val
}

@ merge_reachable_count PageBtree tree → i {
    : ( Vec i ) ids ( vec_new [i] )
    : !v NurlDbErr got ( page_btree_collect_page_ids tree ids )
    ?? got { F _ → {} T _ → {} }
    : i n ( vec_len [i] ids )
    ( vec_free [i] ids )
    ^ n
}

@ merge_fail s label PageBtree tree → i {
    ( nurl_print label )
    ( nurl_print `\n` )
    ( page_btree_free tree )
    ^ 1
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 80 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 6 {
                : ( Vec u ) key ( merge_key i )
                : ( Vec u ) val ( merge_val i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            ? < ( page_btree_height tree ) 2 { ^ ( merge_fail `height-too-small` tree ) } {}

            : ( Vec u ) k3 ( merge_key 3 )
            : !b NurlDbErr del3 ( page_btree_delete tree k3 )
            ( vec_free [u] k3 )
            ?? del3 {
                F e → { ( nurl_print `delete3 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ^ ( merge_fail `delete3-missing` tree ) }
            }

            : i reachable_before_merge ( merge_reachable_count tree )
            : i retired_before_merge ( page_btree_retired_page_count tree )
            : ( Vec u ) k5 ( merge_key 5 )
            : !b NurlDbErr del5 ( page_btree_delete tree k5 )
            ( vec_free [u] k5 )
            ?? del5 {
                F e → { ( nurl_print `delete5 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ^ ( merge_fail `delete5-missing` tree ) }
            }
            : ( Vec u ) k4_for_delete ( merge_key 4 )
            : !b NurlDbErr del4 ( page_btree_delete tree k4_for_delete )
            ( vec_free [u] k4_for_delete )
            ?? del4 {
                F e → { ( nurl_print `delete4 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ^ ( merge_fail `delete4-missing` tree ) }
            }
            : i reachable_after_merge ( merge_reachable_count tree )
            : i retired_after_merge ( page_btree_retired_page_count tree )
            : i retired_delta - retired_after_merge retired_before_merge
            ? >= reachable_after_merge reachable_before_merge {
                ( nurl_print `merge-did-not-reduce-reachable ` )
                ( nurl_print ( nurl_str_int reachable_before_merge ) )
                ( nurl_print `->` )
                ( nurl_print ( nurl_str_int reachable_after_merge ) )
                ( nurl_print `\n` )
                ( page_btree_free tree )
                ^ 1
            } {}
            ? <= retired_delta 0 {
                ( nurl_print `merge-no-retired-pages\n` )
                ( page_btree_free tree )
                ^ 1
            } {}
            ? != ( page_btree_count tree ) 3 { ^ ( merge_fail `merge-count` tree ) } {}
            : ( Vec u ) k2 ( merge_key 2 )
            : ?( Vec u ) got2 ( page_btree_get tree k2 )
            ( vec_free [u] k2 )
            ?? got2 {
                T value → ( vec_free [u] value )
                F value → { ( vec_free [u] value ) ^ ( merge_fail `remaining-missing` tree ) }
            }
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ( nurl_print `leaf-merge reachable ` )
            ( nurl_print ( nurl_str_int reachable_before_merge ) )
            ( nurl_print `->` )
            ( nurl_print ( nurl_str_int reachable_after_merge ) )
            ( nurl_print ` retired ` )
            ( nurl_print ( nurl_str_int retired_delta ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
