$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ sp_key s prefix i n → ( Vec u ) {
    : ( Vec u ) key ( bytes_from_str prefix )
    ? < n 10 { ( bytes_extend_str key `0` ) } {}
    ( bytes_push_int key n )
    ^ key
}

@ sp_value i n → ( Vec u ) {
    : ( Vec u ) value ( bytes_from_str `value` )
    ( bytes_push_int value n )
    ^ value
}

@ sp_fail s label PageBtree tree → i {
    ( nurl_print label )
    ( nurl_print `\n` )
    ( page_btree_free tree )
    ^ 1
}

@ sp_install_leaf PageBtree tree i page_id s key_s s value_s → !v NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : ( Vec u ) key ( bytes_from_str key_s )
    : ( Vec u ) value ( bytes_from_str value_s )
    ( vec_push [PageBtreeEntry] entries @ PageBtreeEntry { key value } )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf entries 0 1 128 )
    ( __page_btree_entries_free entries )
    ?? payload_r {
        F e → ^ @ !v NurlDbErr { F e }
        T payload → {
            : Page leaf @ Page { page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) leaf )
            ( vec_free [u] payload )
            ^ put_r
        }
    }
}

@ sp_point_root_at_two_leaves PageBtree tree i left_page_id i right_page_id → !v NurlDbErr {
    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : ( Vec u ) left_key ( bytes_from_str `a` )
    : ( Vec u ) right_key ( bytes_from_str `b` )
    ( vec_push [PageBtreeChild] children @ PageBtreeChild { left_page_id left_key } )
    ( vec_push [PageBtreeChild] children @ PageBtreeChild { right_page_id right_key } )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal children 128 )
    ( __page_btree_children_free children )
    ?? payload_r {
        F e → ^ @ !v NurlDbErr { F e }
        T payload → {
            : Page root @ Page { ( page_btree_root_page_id tree ) ( page_kind_internal ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) root )
            ( vec_free [u] payload )
            ^ put_r
        }
    }
}

@ sp_check_policy_catches_mergeable_siblings → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new-bad ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : !v NurlDbErr l1 ( sp_install_leaf tree 20 `a` `one` )
            : !v NurlDbErr l2 ( sp_install_leaf tree 21 `b` `two` )
            ?? l1 { F e → { ( nurl_print `leaf1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            ?? l2 { F e → { ( nurl_print `leaf2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            : !v NurlDbErr root_r ( sp_point_root_at_two_leaves tree 20 21 )
            ?? root_r { F e → { ( nurl_print `root ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            : !v NurlDbErr structural ( page_btree_verify tree )
            ?? structural {
                F e → { ( nurl_print `structural ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            : !v NurlDbErr policy ( page_btree_verify_space_policy tree )
            ?? policy {
                T _ → { ( nurl_print `space-policy-missed-mergeable\n` ) ( page_btree_free tree ) ^ 1 }
                F _ → {}
            }
            ( page_btree_free tree )
        }
    }
    ^ 0
}

@ sp_check_policy_after_rebalance → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 96 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new-good ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ~ i i 0
            ~ < i 56 {
                : ( Vec u ) key ( sp_key `sp` i )
                : ( Vec u ) value ( sp_value i )
                : !v NurlDbErr put_r ( page_btree_put tree key value )
                ( vec_free [u] key )
                ( vec_free [u] value )
                ?? put_r { F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 } T _ → {} }
                = i + i 1
            }
            = i 0
            ~ < i 28 {
                : ( Vec u ) key ( sp_key `sp` i )
                : !b NurlDbErr del_r ( page_btree_delete tree key )
                ( vec_free [u] key )
                ?? del_r {
                    F e → { ( nurl_print `delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                    T removed → ? removed {} { ^ ( sp_fail `delete-missing` tree ) }
                }
                = i + i 1
            }
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            : !v NurlDbErr policy_r ( page_btree_verify_space_policy tree )
            ?? policy_r {
                F e → { ( nurl_print `policy ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ( nurl_print `space-policy reachable ` )
            ( nurl_print ( nurl_str_int ( page_btree_reachable_page_count tree ) ) )
            ( nurl_print ` free ` )
            ( nurl_print ( nurl_str_int ( page_btree_free_page_count tree ) ) )
            ( nurl_print ` retired ` )
            ( nurl_print ( nurl_str_int ( page_btree_retired_page_count tree ) ) )
            ( nurl_print `\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}

@ main → i {
    : i bad ( sp_check_policy_catches_mergeable_siblings )
    ? != bad 0 { ^ bad } {}
    ^ ( sp_check_policy_after_rebalance )
}
