$ `nurl-db/tests/page_case_ledger.nu`

@ ledger_fill_category PageCaseLedger ledger i category i count → v {
    : ~ i k 0
    ~ < k count {
        ( page_case_ledger_record ledger category T )
        = k + k 1
    }
}

@ expect_i s label i got i want → i {
    ( nurl_print label )
    ( nurl_print ` got=` )
    ( nurl_print ( nurl_str_int got ) )
    ( nurl_print ` want=` )
    ( nurl_print ( nurl_str_int want ) )
    ( nurl_print `\n` )
    ? == got want { ^ 0 } {}
    ^ 1
}

@ main → i {
    : ~ i exit_code 0

    : PageCaseLedger fast ( page_case_ledger_new ( page_test_profile_fast ) )
    ( page_case_ledger_record fast ( page_test_category_logical ) T )
    ( page_case_ledger_record fast ( page_test_category_ops ) T )
    ( page_case_ledger_print_summary fast )
    ? != ( expect_i `fast-total` ( page_case_ledger_total fast ) 2 ) 0 { = exit_code 1 } {}
    ? != ( expect_i `fast-ready` ( page_case_ledger_ready_failures fast ) 0 ) 0 { = exit_code 2 } {}
    ( page_case_ledger_free fast )

    : PageCaseLedger under ( page_case_ledger_new ( page_test_profile_release ) )
    ( ledger_fill_category under ( page_test_category_logical ) ( page_test_profile_total_floor ( page_test_profile_release ) ) )
    ( page_case_ledger_print_summary under )
    ? == ( page_case_ledger_ready_failures under ) 0 { = exit_code 3 } {}
    ( page_case_ledger_free under )

    : PageCaseLedger release ( page_case_ledger_new ( page_test_profile_release ) )
    : ~ i category 0
    ~ < category ( page_test_category_count ) {
        ( ledger_fill_category release category ( page_test_category_floor ( page_test_profile_release ) category ) )
        = category + category 1
    }
    ( page_case_ledger_print_summary release )
    ? != ( expect_i `release-total` ( page_case_ledger_total release ) 4200 ) 0 { = exit_code 4 } {}
    ? != ( expect_i `release-ready` ( page_case_ledger_ready_failures release ) 0 ) 0 { = exit_code 5 } {}
    ( page_case_ledger_record release 999 T )
    ? == ( page_case_ledger_failed release ) 0 { = exit_code 6 } {}
    ( page_case_ledger_free release )

    ^ exit_code
}
