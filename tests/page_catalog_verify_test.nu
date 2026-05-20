$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ make_catalog_verify_value i n → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] n )
    : ~ i k 0
    ~ < k n {
        ( vec_push [u] out # u + 65 & k 15 )
        = k + k 1
    }
    ^ out
}

@ insert_duplicate_leaf PageBtree tree i page_id → !v NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : ( Vec u ) dup_key ( bytes_from_str `dup` )
    : ( Vec u ) dup_val ( bytes_from_str `duplicate` )
    ( vec_push [PageBtreeEntry] entries @ PageBtreeEntry { dup_key dup_val } )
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

@ point_root_at_page PageBtree tree i target_page_id → !v NurlDbErr {
    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : ( Vec u ) first_key ( bytes_from_str `dup` )
    ( vec_push [PageBtreeChild] children @ PageBtreeChild { target_page_id first_key } )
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

@ main → i {
    : !PageCatalog NurlDbErr cat_r ( page_catalog_new 128 )
    ?? cat_r {
        F e → { ( nurl_print `catalog-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T catalog → {
            : !v NurlDbErr e1 ( page_catalog_ensure_db catalog 1 `alpha` )
            : !v NurlDbErr e2 ( page_catalog_ensure_db catalog 2 `beta` )
            ?? e1 { F e → { ( nurl_print `ensure-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 } T _ → {} }
            ?? e2 { F e → { ( nurl_print `ensure-beta ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 } T _ → {} }

            : ( Vec u ) k1 ( bytes_from_str `a` )
            : ( Vec u ) k2 ( bytes_from_str `b` )
            : ( Vec u ) v1 ( make_catalog_verify_value 160 )
            : ( Vec u ) v2 ( make_catalog_verify_value 180 )
            : !v NurlDbErr p1 ( page_catalog_put catalog 1 k1 v1 )
            : !v NurlDbErr p2 ( page_catalog_put catalog 2 k2 v2 )
            ( vec_free [u] k1 )
            ( vec_free [u] k2 )
            ( vec_free [u] v1 )
            ( vec_free [u] v2 )
            ?? p1 { F e → { ( nurl_print `put-alpha ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 } T _ → {} }
            ?? p2 { F e → { ( nurl_print `put-beta ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 } T _ → {} }

            : !v NurlDbErr verify_good ( page_catalog_verify catalog )
            ?? verify_good {
                F e → { ( nurl_print `verify-good ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 }
                T _ → {}
            }

            : ?PageBtree t1_opt ( page_catalog_tree catalog 1 )
            : ?PageBtree t2_opt ( page_catalog_tree catalog 2 )
            ?? t1_opt {
                F _ → { ( nurl_print `missing-alpha-tree\n` ) ( page_catalog_free catalog ) ^ 1 }
                T t1 → {
                    ?? t2_opt {
                        F _ → { ( nurl_print `missing-beta-tree\n` ) ( page_catalog_free catalog ) ^ 1 }
                        T t2 → {
                            : i duplicate_page_id ( page_btree_root_page_id t1 )
                            : !v NurlDbErr dup_leaf ( insert_duplicate_leaf t2 duplicate_page_id )
                            ?? dup_leaf { F e → { ( nurl_print `dup-leaf ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 } T _ → {} }
                            : !v NurlDbErr bad_root ( point_root_at_page t2 duplicate_page_id )
                            ?? bad_root { F e → { ( nurl_print `bad-root ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 } T _ → {} }
                            : !v NurlDbErr tree2_ok ( page_btree_verify t2 )
                            ?? tree2_ok {
                                F e → { ( nurl_print `tree2-standalone ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_catalog_free catalog ) ^ 1 }
                                T _ → {}
                            }
                        }
                    }
                }
            }

            : !v NurlDbErr verify_bad ( page_catalog_verify catalog )
            ?? verify_bad {
                T _ → { ( nurl_print `catalog-verify-missed-duplicate\n` ) ( page_catalog_free catalog ) ^ 1 }
                F _ → {}
            }
            ( nurl_print `catalog-verify-ok\n` )
            ( page_catalog_free catalog )
        }
    }
    ^ 0
}
