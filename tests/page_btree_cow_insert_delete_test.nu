$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ cowidkey i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str `cid` )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ cowidval i n → ( Vec u ) {
    : ( Vec u ) val ( bytes_from_str `value` )
    ( bytes_push_int val n )
    ^ val
}

@ fail_cow_insert_delete s label PageBtree tree → i {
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
                : ( Vec u ) key ( cowidkey i )
                : ( Vec u ) val ( cowidval i )
                : !v NurlDbErr put_r ( page_btree_put tree key val )
                ( vec_free [u] key )
                ( vec_free [u] val )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            : i pages_before_delete ( page_btree_page_count tree )
            : i retired_before_delete ( page_btree_retired_page_count tree )
            ? < ( page_btree_height tree ) 3 { ^ ( fail_cow_insert_delete `height-too-small` tree ) } {}

            : ( Vec u ) delete_key ( cowidkey 13 )
            : !b NurlDbErr del_r ( page_btree_delete tree delete_key )
            ( vec_free [u] delete_key )
            ?? del_r {
                F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ^ ( fail_cow_insert_delete `delete-missing` tree ) }
            }
            : i retired_after_delete ( page_btree_retired_page_count tree )
            : i delete_retired_delta - retired_after_delete retired_before_delete
            ? | <= delete_retired_delta 0 >= delete_retired_delta pages_before_delete {
                ( nurl_print `cow-delete-retired-delta-bad ` )
                ( nurl_print ( nurl_str_int delete_retired_delta ) )
                ( nurl_print ` pages ` )
                ( nurl_print ( nurl_str_int pages_before_delete ) )
                ( nurl_print `\n` )
                ( page_btree_free tree )
                ^ 1
            } {}
            ? != ( page_btree_count tree ) 23 { ^ ( fail_cow_insert_delete `delete-count` tree ) } {}

            : i pages_before_insert ( page_btree_page_count tree )
            : i retired_before_insert ( page_btree_retired_page_count tree )
            : ( Vec u ) insert_key ( bytes_from_str `cid12x` )
            : ( Vec u ) insert_val ( bytes_from_str `inserted` )
            : !v NurlDbErr ins_r ( page_btree_put tree insert_key insert_val )
            ( vec_free [u] insert_val )
            ?? ins_r {
                F e → { ( nurl_print `insert ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] insert_key ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            : i retired_after_insert ( page_btree_retired_page_count tree )
            : i insert_retired_delta - retired_after_insert retired_before_insert
            ? | <= insert_retired_delta 0 >= insert_retired_delta pages_before_insert {
                ( nurl_print `cow-insert-retired-delta-bad ` )
                ( nurl_print ( nurl_str_int insert_retired_delta ) )
                ( nurl_print ` pages ` )
                ( nurl_print ( nurl_str_int pages_before_insert ) )
                ( nurl_print `\n` )
                ( vec_free [u] insert_key )
                ( page_btree_free tree )
                ^ 1
            } {}
            : ?( Vec u ) got ( page_btree_get tree insert_key )
            ?? got {
                T value → {
                    : String s1 ( bytes_to_str value )
                    : b ok != 0 ( nurl_str_eq ( string_data s1 ) `inserted` )
                    ( string_free s1 )
                    ( vec_free [u] value )
                    ? ok {} {
                        ( vec_free [u] insert_key )
                        ^ ( fail_cow_insert_delete `insert-value` tree )
                    }
                }
                F value → {
                    ( vec_free [u] value )
                    ( vec_free [u] insert_key )
                    ^ ( fail_cow_insert_delete `insert-missing` tree )
                }
            }
            ( vec_free [u] insert_key )
            ? != ( page_btree_count tree ) 24 { ^ ( fail_cow_insert_delete `insert-count` tree ) } {}
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ( nurl_print `cow-delete-retired ` )
            ( nurl_print ( nurl_str_int delete_retired_delta ) )
            ( nurl_print ` cow-insert-retired ` )
            ( nurl_print ( nurl_str_int insert_retired_delta ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
