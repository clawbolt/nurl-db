$ `nurl-db/tests/page_case_ledger.nu`

@ expect_floor s label i got i want → i {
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
    ? != ( expect_floor `profile-fast` ( page_test_profile_from_name `fast` ) ( page_test_profile_fast ) ) 0 { = exit_code 1 } {}
    ? != ( expect_floor `profile-release` ( page_test_profile_from_name `release` ) ( page_test_profile_release ) ) 0 { = exit_code 2 } {}
    ? != ( expect_floor `floor-release` ( page_test_profile_total_floor ( page_test_profile_release ) ) 4200 ) 0 { = exit_code 3 } {}
    ? != ( expect_floor `floor-logical` ( page_test_category_floor ( page_test_profile_release ) ( page_test_category_logical ) ) 1050 ) 0 { = exit_code 4 } {}
    ? != ( expect_floor `floor-deterministic` ( page_test_category_floor ( page_test_profile_release ) ( page_test_category_deterministic ) ) 840 ) 0 { = exit_code 5 } {}
    ? != ( expect_floor `floor-regression` ( page_test_category_floor ( page_test_profile_release ) ( page_test_category_regression ) ) 210 ) 0 { = exit_code 6 } {}
    ^ exit_code
}
