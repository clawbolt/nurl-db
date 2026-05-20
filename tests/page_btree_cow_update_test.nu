$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ cowkey i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `cu` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ cowval i n → ( Vec u ) {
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
            ~ < i 24 {
                : ( Vec u ) key ( cowkey i )
                : ( Vec u ) val ( cowval i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : i pages_before ( page_btree_page_count tree )
            : i retired_before ( page_btree_retired_page_count tree )
            : i height_before ( page_btree_height tree )
            ? < height_before 3 { ( nurl_print `height-too-small\n` ) ( page_btree_free tree ) ^ 1 } {}
            : ( Vec u ) target ( cowkey 12 )
            : ( Vec u ) updated ( bytes_from_str `updated-value` )
            : !v NurlDbErr upd_r ( page_btree_put tree target updated )
            ( vec_free [u] updated )
            ?? upd_r { F e → { ( nurl_print `update ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] target ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            : i retired_after ( page_btree_retired_page_count tree )
            : i retired_delta - retired_after retired_before
            ? | <= retired_delta 0 >= retired_delta pages_before {
                ( nurl_print `cow-retired-delta-bad ` )
                ( nurl_print ( nurl_str_int retired_delta ) )
                ( nurl_print ` pages ` )
                ( nurl_print ( nurl_str_int pages_before ) )
                ( nurl_print `\n` )
                ( vec_free [u] target )
                ( page_btree_free tree )
                ^ 1
            } {}
            : ?( Vec u ) got ( page_btree_get tree target )
            ?? got {
                T value → {
                    : String s1 ( bytes_to_str value )
                    : b ok != 0 ( nurl_str_eq ( string_data s1 ) `updated-value` )
                    ( string_free s1 )
                    ( vec_free [u] value )
                    ? ok {} {
                        ( nurl_print `bad-updated-value\n` )
                        ( vec_free [u] target )
                        ( page_btree_free tree )
                        ^ 1
                    }
                }
                F empty → {
                    ( vec_free [u] empty )
                    ( nurl_print `missing-updated-value\n` )
                    ( vec_free [u] target )
                    ( page_btree_free tree )
                    ^ 1
                }
            }
            ( vec_free [u] target )
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ( nurl_print `cow-update-retired ` )
            ( nurl_print ( nurl_str_int retired_delta ) )
            ( nurl_print ` of ` )
            ( nurl_print ( nurl_str_int pages_before ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
