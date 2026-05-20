$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`

@ ib_key i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `ib` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ ib_value i n → ( Vec u ) {
    : ( Vec u ) value ( bytes_from_str `value` )
    ( bytes_push_int value n )
    ^ value
}

@ ib_fail s label PageBtree tree → i {
    ( nurl_print label )
    ( nurl_print `\n` )
    ( page_btree_free tree )
    ^ 1
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 96 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 56 {
                : ( Vec u ) key ( ib_key i )
                : ( Vec u ) val ( ib_value i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : i height_before ( page_btree_height tree )
            ? < height_before 4 { ^ ( ib_fail `height-too-small` tree ) } {}
            : i retired_before ( page_btree_retired_page_count tree )
            = i 0
            ~ < i 28 {
                : ( Vec u ) key ( ib_key i )
                : !b NurlDbErr del_r ( page_btree_delete tree key )
                ( vec_free [u] key )
                ?? del_r {
                    F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                    T removed → ? removed {} { ^ ( ib_fail `delete-missing` tree ) }
                }
                = i + i 1
            }
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ? != ( page_btree_count tree ) 28 { ^ ( ib_fail `count-after-delete` tree ) } {}
            : ( Vec u ) missing_key ( ib_key 4 )
            : ?( Vec u ) missing ( page_btree_get tree missing_key )
            ( vec_free [u] missing_key )
            ?? missing {
                T value → { ( vec_free [u] value ) ^ ( ib_fail `deleted-key-visible` tree ) }
                F value → ( vec_free [u] value )
            }
            : ( Vec u ) present_key ( ib_key 40 )
            : ?( Vec u ) present ( page_btree_get tree present_key )
            ( vec_free [u] present_key )
            ?? present {
                T value → ( vec_free [u] value )
                F value → { ( vec_free [u] value ) ^ ( ib_fail `present-key-missing` tree ) }
            }
            : i height_after ( page_btree_height tree )
            : i retired_after ( page_btree_retired_page_count tree )
            : i retired_delta - retired_after retired_before
            ? <= retired_delta 0 { ^ ( ib_fail `no-retired-pages` tree ) } {}
            ( nurl_print `internal-rebalance height ` )
            ( nurl_print ( nurl_str_int height_before ) )
            ( nurl_print `->` )
            ( nurl_print ( nurl_str_int height_after ) )
            ( nurl_print ` retired ` )
            ( nurl_print ( nurl_str_int retired_delta ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
