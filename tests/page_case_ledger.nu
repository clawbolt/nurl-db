// nurl-db/tests/page_case_ledger.nu - shared logical case accounting.

$ `nurl-db/tests/page_test_profiles.nu`

: PageCaseLedgerState {
    i profile
    i total
    i failed
    i logical
    i deterministic
    i fault
    i crash
    i corruption
    i ops
    i regression
}

: PageCaseLedger { s ctl }

@ page_case_ledger_new i profile → PageCaseLedger {
    : *PageCaseLedgerState st # *PageCaseLedgerState ( nurl_alloc Z PageCaseLedgerState )
    = . st profile profile
    = . st total 0
    = . st failed 0
    = . st logical 0
    = . st deterministic 0
    = . st fault 0
    = . st crash 0
    = . st corruption 0
    = . st ops 0
    = . st regression 0
    ^ @ PageCaseLedger { # s st }
}

@ page_case_ledger_free PageCaseLedger ledger → v {
    ( nurl_free . ledger ctl )
}

@ page_case_ledger_record PageCaseLedger ledger i category b ok → v {
    : *PageCaseLedgerState st # *PageCaseLedgerState . ledger ctl
    = . st total + . st total 1
    ? == category ( page_test_category_logical ) { = . st logical + . st logical 1 } {}
    ? == category ( page_test_category_deterministic ) { = . st deterministic + . st deterministic 1 } {}
    ? == category ( page_test_category_fault ) { = . st fault + . st fault 1 } {}
    ? == category ( page_test_category_crash ) { = . st crash + . st crash 1 } {}
    ? == category ( page_test_category_corruption ) { = . st corruption + . st corruption 1 } {}
    ? == category ( page_test_category_ops ) { = . st ops + . st ops 1 } {}
    ? == category ( page_test_category_regression ) { = . st regression + . st regression 1 } {}
    ? ok {} {
        = . st failed + . st failed 1
    }
    ? | < category 0 >= category ( page_test_category_count ) {
        = . st failed + . st failed 1
    } {}
}

@ page_case_ledger_record_ok PageCaseLedger ledger i category → v {
    ( page_case_ledger_record ledger category T )
}

@ page_case_ledger_record_fail PageCaseLedger ledger i category → v {
    ( page_case_ledger_record ledger category F )
}

@ page_case_ledger_total PageCaseLedger ledger → i {
    : *PageCaseLedgerState st # *PageCaseLedgerState . ledger ctl
    ^ . st total
}

@ page_case_ledger_failed PageCaseLedger ledger → i {
    : *PageCaseLedgerState st # *PageCaseLedgerState . ledger ctl
    ^ . st failed
}

@ page_case_ledger_profile PageCaseLedger ledger → i {
    : *PageCaseLedgerState st # *PageCaseLedgerState . ledger ctl
    ^ . st profile
}

@ page_case_ledger_category_total PageCaseLedger ledger i category → i {
    : *PageCaseLedgerState st # *PageCaseLedgerState . ledger ctl
    ? == category ( page_test_category_logical ) { ^ . st logical } {}
    ? == category ( page_test_category_deterministic ) { ^ . st deterministic } {}
    ? == category ( page_test_category_fault ) { ^ . st fault } {}
    ? == category ( page_test_category_crash ) { ^ . st crash } {}
    ? == category ( page_test_category_corruption ) { ^ . st corruption } {}
    ? == category ( page_test_category_ops ) { ^ . st ops } {}
    ? == category ( page_test_category_regression ) { ^ . st regression } {}
    ^ 0
}

@ page_case_ledger_missing_total PageCaseLedger ledger → i {
    : i floor ( page_test_profile_total_floor ( page_case_ledger_profile ledger ) )
    : i total ( page_case_ledger_total ledger )
    ? < total floor { ^ - floor total } {}
    ^ 0
}

@ page_case_ledger_missing_category PageCaseLedger ledger i category → i {
    : i floor ( page_test_category_floor ( page_case_ledger_profile ledger ) category )
    : i total ( page_case_ledger_category_total ledger category )
    ? < total floor { ^ - floor total } {}
    ^ 0
}

@ page_case_ledger_ready_failures PageCaseLedger ledger → i {
    : ~ i failures ( page_case_ledger_failed ledger )
    ? > ( page_case_ledger_missing_total ledger ) 0 {
        = failures + failures 1
    } {}
    : ~ i category 0
    ~ < category ( page_test_category_count ) {
        ? > ( page_case_ledger_missing_category ledger category ) 0 {
            = failures + failures 1
        } {}
        = category + category 1
    }
    ^ failures
}

@ page_case_ledger_print_category PageCaseLedger ledger i category → v {
    ( nurl_print `coverage-category profile=` )
    ( nurl_print ( page_test_profile_name ( page_case_ledger_profile ledger ) ) )
    ( nurl_print ` name=` )
    ( nurl_print ( page_test_category_name category ) )
    ( nurl_print ` total=` )
    ( nurl_print ( nurl_str_int ( page_case_ledger_category_total ledger category ) ) )
    ( nurl_print ` floor=` )
    ( nurl_print ( nurl_str_int ( page_test_category_floor ( page_case_ledger_profile ledger ) category ) ) )
    ( nurl_print ` missing=` )
    ( nurl_print ( nurl_str_int ( page_case_ledger_missing_category ledger category ) ) )
    ( nurl_print `\n` )
}

@ page_case_ledger_print_summary PageCaseLedger ledger → v {
    ( nurl_print `coverage-summary profile=` )
    ( nurl_print ( page_test_profile_name ( page_case_ledger_profile ledger ) ) )
    ( nurl_print ` total=` )
    ( nurl_print ( nurl_str_int ( page_case_ledger_total ledger ) ) )
    ( nurl_print ` failed=` )
    ( nurl_print ( nurl_str_int ( page_case_ledger_failed ledger ) ) )
    ( nurl_print ` floor=` )
    ( nurl_print ( nurl_str_int ( page_test_profile_total_floor ( page_case_ledger_profile ledger ) ) ) )
    ( nurl_print ` missing=` )
    ( nurl_print ( nurl_str_int ( page_case_ledger_missing_total ledger ) ) )
    ( nurl_print ` ready_failures=` )
    ( nurl_print ( nurl_str_int ( page_case_ledger_ready_failures ledger ) ) )
    ( nurl_print `\n` )
    : ~ i category 0
    ~ < category ( page_test_category_count ) {
        ( page_case_ledger_print_category ledger category )
        = category + category 1
    }
}
