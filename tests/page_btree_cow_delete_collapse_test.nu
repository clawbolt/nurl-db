$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ collapse_big_value s prefix → ( Vec u ) {
    : ( Vec u ) out ( bytes_from_str prefix )
    ( bytes_extend_str out `-abcdefghijklmnopqrstuvwxyz` )
    ^ out
}

@ collapse_reachable_count PageBtree tree → i {
    : ( Vec i ) ids ( vec_new [i] )
    : !v NurlDbErr got ( page_btree_collect_page_ids tree ids )
    ?? got { F _ → {} T _ → {} }
    : i n ( vec_len [i] ids )
    ( vec_free [i] ids )
    ^ n
}

@ collapse_fail s label PageBtree tree → i {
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
            : ( Vec u ) k0 ( bytes_from_str `dc00` )
            : ( Vec u ) k1 ( bytes_from_str `dc01` )
            : ( Vec u ) v0 ( collapse_big_value `left` )
            : ( Vec u ) v1 ( collapse_big_value `right` )
            : !v NurlDbErr p0 ( page_btree_put tree k0 v0 )
            : !v NurlDbErr p1 ( page_btree_put tree k1 v1 )
            ( vec_free [u] v0 )
            ( vec_free [u] v1 )
            ?? p0 { F e → { ( nurl_print `put0 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            ?? p1 { F e → { ( nurl_print `put1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            ? != ( page_btree_root_kind tree ) ( page_kind_internal ) { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `expected-internal-root` tree ) } {}
            : i reachable_before ( collapse_reachable_count tree )
            : i retired_before ( page_btree_retired_page_count tree )
            : !b NurlDbErr del0 ( page_btree_delete tree k0 )
            ?? del0 {
                F e → { ( nurl_print `delete0 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `delete0-missing` tree ) }
            }
            : i reachable_after ( collapse_reachable_count tree )
            : i retired_after ( page_btree_retired_page_count tree )
            : i retired_delta - retired_after retired_before
            ? != ( page_btree_root_kind tree ) ( page_kind_leaf ) { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `root-not-collapsed` tree ) } {}
            ? != ( page_btree_count tree ) 1 { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `collapse-count` tree ) } {}
            ? | <= retired_delta 0 >= retired_delta reachable_before {
                ( nurl_print `collapse-retired-delta-bad ` )
                ( nurl_print ( nurl_str_int retired_delta ) )
                ( nurl_print ` reachable ` )
                ( nurl_print ( nurl_str_int reachable_before ) )
                ( nurl_print `\n` )
                ( vec_free [u] k0 )
                ( vec_free [u] k1 )
                ( page_btree_free tree )
                ^ 1
            } {}
            : ?( Vec u ) got1 ( page_btree_get tree k1 )
            ?? got1 {
                T value → ( vec_free [u] value )
                F value → { ( vec_free [u] value ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `remaining-missing` tree ) }
            }
            : !v NurlDbErr verify1 ( page_btree_verify tree )
            ?? verify1 { F e → { ( nurl_print `verify1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ( page_btree_free tree ) ^ 1 } T _ → {} }

            : !b NurlDbErr del1 ( page_btree_delete tree k1 )
            ?? del1 {
                F e → { ( nurl_print `delete1 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ( page_btree_free tree ) ^ 1 }
                T removed → ? removed {} { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `delete1-missing` tree ) }
            }
            ? != ( page_btree_root_kind tree ) ( page_kind_leaf ) { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `empty-root-kind` tree ) } {}
            ? != ( page_btree_count tree ) 0 { ( vec_free [u] k0 ) ( vec_free [u] k1 ) ^ ( collapse_fail `empty-count` tree ) } {}
            : !v NurlDbErr verify2 ( page_btree_verify tree )
            ?? verify2 { F e → { ( nurl_print `verify2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( vec_free [u] k0 ) ( vec_free [u] k1 ) ( page_btree_free tree ) ^ 1 } T _ → {} }
            ( nurl_print `cow-delete-collapse reachable ` )
            ( nurl_print ( nurl_str_int reachable_before ) )
            ( nurl_print `->` )
            ( nurl_print ( nurl_str_int reachable_after ) )
            ( nurl_print ` retired ` )
            ( nurl_print ( nurl_str_int retired_delta ) )
            ( nurl_print `\n` )
            ( vec_free [u] k0 )
            ( vec_free [u] k1 )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
