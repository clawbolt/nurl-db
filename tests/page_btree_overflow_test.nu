$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/core/vec.nu`

@ cleanup_overflow_dir s dir → v {
    : String p ( page_file_path dir )
    ? ( file_exists ( string_data p ) ) {
        : !v IoErr _ ( file_delete ( string_data p ) )
    } {}
    ( string_free p )
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ make_large_value i n → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] n )
    : ~ i k 0
    ~ < k n {
        ( vec_push [u] out # u + 65 & k 15 )
        = k + k 1
    }
    ^ out
}

@ first_overflow_page_id PageBtree tree → i {
    : ~ i page_id 0
    ~ < page_id ( page_btree_next_page_id tree ) {
        : !Page NurlDbErr page_r ( page_cache_get_clone ( page_btree_cache tree ) page_id )
        ?? page_r {
            T page → {
                : i kind . page kind
                ( page_free page )
                ? == kind ( page_kind_overflow ) { ^ page_id } {}
            }
            F _ → {}
        }
        = page_id + page_id 1
    }
    ^ -1
}

@ expect_large ( Vec u ) got ( Vec u ) want s label → i {
    ? ( bytes_eq got want ) { ^ 0 } {}
    ( nurl_print `FAIL ` )
    ( nurl_print label )
    ( nurl_print `\n` )
    ^ 1
}

@ main → i {
    : s dir `nurl_db_page_btree_overflow_test`
    ( cleanup_overflow_dir dir )
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
        T tree → {
            : ( Vec u ) key ( bytes_from_str `big` )
            : ( Vec u ) value ( make_large_value 180 )
            : !v NurlDbErr put_r ( page_btree_put tree key value )
            ?? put_r {
                F e → { ( nurl_print `put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }
            ? <= ( page_btree_overflow_page_count tree ) 0 {
                ( nurl_print `no-overflow-pages\n` )
                ( page_btree_free tree )
                ^ 1
            } {}
            : ?( Vec u ) got ( page_btree_get tree key )
            ?? got {
                T bytes → {
                    ? != ( expect_large bytes value `get-big` ) 0 {
                        ( vec_free [u] bytes )
                        ( page_btree_free tree )
                        ^ 1
                    } {}
                    ( vec_free [u] bytes )
                }
                F bytes → {
                    ( vec_free [u] bytes )
                    ( page_btree_free tree )
                    ^ 1
                }
            }
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → { ( nurl_print `verify ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T _ → {}
            }

            : i root_id ( page_btree_root_page_id tree )
            : i next_id ( page_btree_next_page_id tree )
            : !PageFile NurlDbErr pf_r ( page_file_open dir 128 )
            ?? pf_r {
                F e → { ( nurl_print `page-file ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                T pf → {
                    : !i NurlDbErr flushed ( page_btree_flush_dirty tree pf )
                    ?? flushed {
                        F e → { ( nurl_print `flush ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free tree ) ^ 1 }
                        T _ → {}
                    }
                    : !v NurlDbErr close_pf ( page_file_close pf )
                    ?? close_pf { T _ → {} F _ → {} }
                }
            }
            ( page_btree_free tree )

            : !PageBtree NurlDbErr loaded_r ( page_btree_new 128 )
            ?? loaded_r {
                F e → { ( nurl_print `loaded-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ^ 1 }
                T loaded → {
                    : !PageFile NurlDbErr pf2_r ( page_file_open_existing dir 128 )
                    ?? pf2_r {
                        F e → { ( nurl_print `page-file2 ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free loaded ) ^ 1 }
                        T pf2 → {
                            : !v NurlDbErr load_r ( page_btree_load_from_page_file loaded pf2 root_id next_id 999 )
                            ?? load_r {
                                F e → { ( nurl_print `load ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free loaded ) ^ 1 }
                                T _ → {}
                            }
                            : !v NurlDbErr close_pf2 ( page_file_close pf2 )
                            ?? close_pf2 { T _ → {} F _ → {} }
                        }
                    }
                    : ?( Vec u ) got2 ( page_btree_get loaded key )
                    ?? got2 {
                        T bytes → {
                            ? != ( expect_large bytes value `loaded-big` ) 0 {
                                ( vec_free [u] bytes )
                                ( page_btree_free loaded )
                                ^ 1
                            } {}
                            ( vec_free [u] bytes )
                        }
                        F bytes → {
                            ( vec_free [u] bytes )
                            ( page_btree_free loaded )
                            ^ 1
                        }
                    }
                    : i overflow_id ( first_overflow_page_id loaded )
                    ? < overflow_id 0 {
                        ( nurl_print `missing-overflow-id\n` )
                        ( page_btree_free loaded )
                        ^ 1
                    } {}
                    : ( Vec u ) bad_payload ( bytes_from_str `` )
                    : Page bad_page @ Page { overflow_id ( page_kind_leaf ) 0 bad_payload }
                    : !v NurlDbErr bad_put ( page_cache_insert_dirty ( page_btree_cache loaded ) bad_page )
                    ( vec_free [u] bad_payload )
                    ?? bad_put {
                        F e → { ( nurl_print `bad-put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) ( page_btree_free loaded ) ^ 1 }
                        T _ → {}
                    }
                    : !v NurlDbErr bad_verify ( page_btree_verify loaded )
                    ?? bad_verify {
                        T _ → { ( nurl_print `verify-missed-overflow\n` ) ( page_btree_free loaded ) ^ 1 }
                        F _ → {}
                    }
                    ( page_btree_free loaded )
                }
            }

            ( vec_free [u] key )
            ( vec_free [u] value )
        }
    }
    ( cleanup_overflow_dir dir )
    ( nurl_print `overflow-ok\n` )
    ^ 0
}
