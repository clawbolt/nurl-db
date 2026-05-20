$ `nurl-db/src/db.nu`
$ `nurl-db/tests/page_case_ledger.nu`
$ `stdlib/std/bytes.nu`

@ shape_key i idx → ( Vec u ) {
    : String key ( string_from `s` )
    ( string_push_int key idx )
    : ( Vec u ) out ( bytes_from_str ( string_data key ) )
    ( string_free key )
    ^ out
}

@ shape_value i idx → ( Vec u ) {
    : String value ( string_from `value-` )
    ( string_push_int value idx )
    : ( Vec u ) out ( bytes_from_str ( string_data value ) )
    ( string_free value )
    ^ out
}

@ shape_large_value i size → ( Vec u ) {
    : ( Vec u ) out ( vec_with_cap [u] size )
    : ~ i k 0
    ~ < k size {
        ( vec_push [u] out # u 88 )
        = k + k 1
    }
    ^ out
}

@ shape_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_deterministic ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ shape_bytes_eq ( Vec u ) a ( Vec u ) b → b {
    ? != ( vec_len [u] a ) ( vec_len [u] b ) { ^ F } {}
    : ~ i k 0
    ~ < k ( vec_len [u] a ) {
        : ?u av ( vec_get [u] a k )
        : ?u bv ( vec_get [u] b k )
        ?? av {
            T abyte → ?? bv {
                T bbyte → ? != abyte bbyte { ^ F } {}
                F _ → ^ F
            }
            F _ → ^ F
        }
        = k + k 1
    }
    ^ T
}

@ shape_put PageCaseLedger ledger PageBtree tree i key_num i value_num → i {
    : ( Vec u ) key ( shape_key key_num )
    : ( Vec u ) value ( shape_value value_num )
    : !v NurlDbErr r ( page_btree_put tree key value )
    : ~ b ok F
    ?? r { T _ → = ok T F e → { ( nurl_print `shape-put ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
    ( vec_free [u] key )
    ( vec_free [u] value )
    ^ ( shape_record ledger ok )
}

@ shape_expect_count PageCaseLedger ledger PageBtree tree i want s label → i {
    : i got ( page_btree_count tree )
    : ~ b ok F
    ? == got want { = ok T } {}
    ( nurl_print label ) ( nurl_print ` count=` ) ( nurl_print ( nurl_str_int got ) ) ( nurl_print ` want=` ) ( nurl_print ( nurl_str_int want ) ) ( nurl_print `\n` )
    ^ ( shape_record ledger ok )
}

@ shape_expect_height_at_least PageCaseLedger ledger PageBtree tree i want s label → i {
    : i got ( page_btree_height tree )
    : ~ b ok F
    ? >= got want { = ok T } {}
    ( nurl_print label ) ( nurl_print ` height=` ) ( nurl_print ( nurl_str_int got ) ) ( nurl_print ` min=` ) ( nurl_print ( nurl_str_int want ) ) ( nurl_print `\n` )
    ^ ( shape_record ledger ok )
}

@ shape_expect_get PageCaseLedger ledger PageBtree tree i key_num i value_num s label → i {
    : ( Vec u ) key ( shape_key key_num )
    : ( Vec u ) want ( shape_value value_num )
    : ?( Vec u ) got ( page_btree_get tree key )
    : ~ b ok F
    ?? got {
        T value → {
            ? ( shape_bytes_eq value want ) { = ok T } {}
            ( vec_free [u] value )
        }
        F empty → ( vec_free [u] empty )
    }
    ( nurl_print label ) ( nurl_print ` ` ) ? ok { ( nurl_print `ok` ) } { ( nurl_print `mismatch` ) } ( nurl_print `\n` )
    ( vec_free [u] key )
    ( vec_free [u] want )
    ^ ( shape_record ledger ok )
}

@ shape_verify PageCaseLedger ledger PageBtree tree s label → i {
    : !v NurlDbErr verify_r ( page_btree_verify tree )
    : ~ b ok F
    ?? verify_r { T _ → = ok T F e → { ( nurl_print label ) ( nurl_print ` ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
    ^ ( shape_record ledger ok )
}

@ main → i {
    : ~ i exit_code 0
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : !PageBtree NurlDbErr tree_r ( page_btree_new 192 )
    ?? tree_r {
        F e → { ( nurl_print `tree-new ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 1 }
        T tree → {
            : ~ i k 0
            ~ < k 48 {
                ? != ( shape_put ledger tree k k ) 0 { = exit_code 2 } {}
                = k + k 1
            }
            ? != ( shape_expect_count ledger tree 48 `shape-count-initial` ) 0 { = exit_code 3 } {}
            ? != ( shape_expect_height_at_least ledger tree 2 `shape-height` ) 0 { = exit_code 4 } {}
            ? != ( shape_verify ledger tree `shape-verify-initial` ) 0 { = exit_code 5 } {}
            ? != ( shape_put ledger tree 5 500 ) 0 { = exit_code 6 } {}
            ? != ( shape_expect_get ledger tree 5 500 `shape-update-get` ) 0 { = exit_code 7 } {}
            : ~ i d 0
            ~ < d 12 {
                : ( Vec u ) key ( shape_key d )
                : !b NurlDbErr del_r ( page_btree_delete tree key )
                ?? del_r { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F e → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) ( nurl_print `shape-delete ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 8 } }
                ( vec_free [u] key )
                = d + d 1
            }
            ? != ( shape_expect_count ledger tree 36 `shape-count-after-delete` ) 0 { = exit_code 9 } {}
            ? != ( shape_verify ledger tree `shape-verify-after-delete` ) 0 { = exit_code 10 } {}
            : ( Vec u ) big_key ( shape_key 900 )
            : ( Vec u ) big_value ( shape_large_value 512 )
            : !v NurlDbErr big_r ( page_btree_put tree big_key big_value )
            ?? big_r { T _ → ( page_case_ledger_record ledger ( page_test_category_deterministic ) T ) F e → { ( page_case_ledger_record ledger ( page_test_category_deterministic ) F ) ( nurl_print `shape-big ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) = exit_code 11 } }
            ( vec_free [u] big_key )
            ( vec_free [u] big_value )
            : ~ b has_overflow F
            ? > ( page_btree_overflow_page_count tree ) 0 { = has_overflow T } {}
            ? != ( shape_record ledger has_overflow ) 0 { = exit_code 12 } {}
            ? != ( shape_verify ledger tree `shape-verify-overflow` ) 0 { = exit_code 13 } {}
            ( page_btree_free tree )
        }
    }
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 14 } {}
    ( page_case_ledger_free ledger )
    ^ exit_code
}
