$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ splitkey i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `cs` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ splitval i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `v` )
    ( bytes_push_int val n )
    ^ val
}

@ split_reachable_count PageBtree tree → i {
    : ( Vec i ) ids ( vec_new [i] )
    : !v NurlDbErr got ( page_btree_collect_page_ids tree ids )
    ?? got { F _ → {} T _ → {} }
    : i n ( vec_len [i] ids )
    ( vec_free [i] ids )
    ^ n
}

@ split_fail s label PageBtree tree → i {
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
            ~ < i 8 {
                : ( Vec u ) key ( splitkey i )
                : ( Vec u ) val ( splitval i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : i reachable_before ( split_reachable_count tree )
            : i retired_before ( page_btree_retired_page_count tree )
            : i height_before ( page_btree_height tree )
            ? < height_before 2 { ^ ( split_fail `height-too-small` tree ) } {}

            : ( Vec u ) key ( bytes_from_str `cs03x` )
            : ( Vec u ) val ( bytes_from_str `split-insert` )
            : !v NurlDbErr put_r ( page_btree_put tree key val )
            ( vec_free [u] val )
            ?? put_r {
                F e → { ( nurl_print `split-insert ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] key ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            : i reachable_after ( split_reachable_count tree )
            : i retired_after ( page_btree_retired_page_count tree )
            : i retired_delta - retired_after retired_before
            ? <= reachable_after reachable_before {
                ( nurl_print `reachable-not-grown ` )
                ( nurl_print ( nurl_str_int reachable_before ) )
                ( nurl_print `->` )
                ( nurl_print ( nurl_str_int reachable_after ) )
                ( nurl_print `\n` )
                ( vec_free [u] key )
                ( page_btree_free tree )
                ^ 1
            } {}
            ? | <= retired_delta 0 >= retired_delta reachable_before {
                ( nurl_print `split-retired-delta-bad ` )
                ( nurl_print ( nurl_str_int retired_delta ) )
                ( nurl_print ` reachable ` )
                ( nurl_print ( nurl_str_int reachable_before ) )
                ( nurl_print `\n` )
                ( vec_free [u] key )
                ( page_btree_free tree )
                ^ 1
            } {}
            : ?( Vec u ) got ( page_btree_get tree key )
            ?? got {
                T value → {
                    : String s1 ( bytes_to_str value )
                    : b ok != 0 ( nurl_str_eq ( string_data s1 ) `split-insert` )
                    ( string_free s1 )
                    ( vec_free [u] value )
                    ? ok {} {
                        ( vec_free [u] key )
                        ^ ( split_fail `bad-split-value` tree )
                    }
                }
                F value → {
                    ( vec_free [u] value )
                    ( vec_free [u] key )
                    ^ ( split_fail `missing-split-value` tree )
                }
            }
            ( vec_free [u] key )
            ? != ( page_btree_count tree ) 9 { ^ ( split_fail `bad-count` tree ) } {}
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ( nurl_print `cow-split-reachable ` )
            ( nurl_print ( nurl_str_int reachable_before ) )
            ( nurl_print `->` )
            ( nurl_print ( nurl_str_int reachable_after ) )
            ( nurl_print ` retired ` )
            ( nurl_print ( nurl_str_int retired_delta ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
