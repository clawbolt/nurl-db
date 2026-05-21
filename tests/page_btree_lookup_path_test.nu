$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`

@ lookup_key i n → ( Vec u ) {
    ^ ( ndb_bind_int n )
}

@ lookup_value i n → ( Vec u ) {
    ^ ( ndb_bind_int + n 1000 )
}

@ expect_lookup PageBtree tree i key_num i value_num s label → i {
    : ( Vec u ) key ( lookup_key key_num )
    : ( Vec u ) want ( lookup_value value_num )
    : ?( Vec u ) got ( page_btree_get tree key )
    ( vec_free [u] key )
    ?? got {
        F empty → {
            ( vec_free [u] empty )
            ( vec_free [u] want )
            ( nurl_print label )
            ( nurl_print ` missing\n` )
            ^ 1
        }
        T value → {
            : b ok ( bytes_eq value want )
            ( vec_free [u] value )
            ( vec_free [u] want )
            ? ok { ^ 0 } {}
            ( nurl_print label )
            ( nurl_print ` wrong\n` )
            ^ 2
        }
    }
}

@ expect_missing PageBtree tree i key_num s label → i {
    : ( Vec u ) key ( lookup_key key_num )
    : ?( Vec u ) got ( page_btree_get tree key )
    ( vec_free [u] key )
    ?? got {
        T value → {
            ( vec_free [u] value )
            ( nurl_print label )
            ( nurl_print ` unexpected\n` )
            ^ 1
        }
        F empty → {
            ( vec_free [u] empty )
            ^ 0
        }
    }
}

@ main → i {
    : !PageBtree NurlDbErr tree_r ( page_btree_new 128 )
    ?? tree_r {
        F e → {
            ( nurl_print `tree-new ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ^ 1
        }
        T tree → {
            : ~ i i 0
            ~ < i 120 {
                : i key_num * i 2
                : ( Vec u ) key ( lookup_key key_num )
                : ( Vec u ) value ( lookup_value key_num )
                : !v NurlDbErr put_r ( page_btree_put tree key value )
                ( vec_free [u] key )
                ( vec_free [u] value )
                ?? put_r {
                    F e → {
                        ( nurl_print `put ` )
                        ( nurl_print ( ndb_err_msg e ) )
                        ( nurl_print `\n` )
                        ( page_btree_free tree )
                        ^ 2
                    }
                    T _ → {}
                }
                = i + i 1
            }

            ? < ( page_btree_height tree ) 3 {
                ( nurl_print `height-too-small ` )
                ( nurl_print ( nurl_str_int ( page_btree_height tree ) ) )
                ( nurl_print `\n` )
                ( page_btree_free tree )
                ^ 3
            } {}
            ? != ( page_btree_count tree ) 120 {
                ( nurl_print `count ` )
                ( nurl_print ( nurl_str_int ( page_btree_count tree ) ) )
                ( nurl_print `\n` )
                ( page_btree_free tree )
                ^ 4
            } {}
            ? != ( expect_lookup tree 0 0 `first-key` ) 0 { ( page_btree_free tree ) ^ 5 } {}
            ? != ( expect_lookup tree 120 120 `middle-key` ) 0 { ( page_btree_free tree ) ^ 6 } {}
            ? != ( expect_lookup tree 238 238 `last-key` ) 0 { ( page_btree_free tree ) ^ 7 } {}
            ? != ( expect_missing tree 119 `between-children-missing` ) 0 { ( page_btree_free tree ) ^ 8 } {}
            ? != ( expect_missing tree 999 `after-last-missing` ) 0 { ( page_btree_free tree ) ^ 9 } {}
            : !v NurlDbErr verify_r ( page_btree_verify tree )
            ?? verify_r {
                F e → {
                    ( nurl_print `verify ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                    ( page_btree_free tree )
                    ^ 10
                }
                T _ → {}
            }
            ( nurl_print `lookup-path-ok\n` )
            ( page_btree_free tree )
        }
    }
    ^ 0
}
