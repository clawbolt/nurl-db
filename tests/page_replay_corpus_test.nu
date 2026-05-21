$ `nurl-db/tests/page_case_ledger.nu`
$ `nurl-db/tests/page_crash_histories.nu`

@ replay_corpus_record PageCaseLedger ledger b ok → i {
    ( page_case_ledger_record ledger ( page_test_category_crash ) ok )
    ? ok { ^ 0 } {}
    ^ 1
}

@ replay_corpus_run PageCaseLedger ledger i seed i history → i {
    ( nurl_print `replay-corpus seed=` )
    ( nurl_print ( nurl_str_int seed ) )
    ( nurl_print ` history=` )
    ( nurl_print ( nurl_str_int history ) )
    ( nurl_print ` name=` )
    ( nurl_print ( page_crash_history_name history ) )
    ( nurl_print `\n` )
    : i failures ( page_crash_history_run seed history )
    ? == failures 0 {
        ^ ( replay_corpus_record ledger T )
    } {}
    ^ ( replay_corpus_record ledger F )
}

@ main → i {
    : PageCaseLedger ledger ( page_case_ledger_new ( page_test_profile_fast ) )
    : ~ i exit_code 0
    : ~ i seed_index 0
    ~ < seed_index 3 {
        : ~ i seed 17
        ? == seed_index 1 { = seed 42 } {}
        ? == seed_index 2 { = seed 99 } {}
        : ~ i history 0
        ~ < history ( page_crash_history_count ) {
            ? != ( replay_corpus_run ledger seed history ) 0 { = exit_code 1 } {}
            = history + history 1
        }
        = seed_index + seed_index 1
    }
    ? != ( replay_corpus_run ledger 2026 2 ) 0 { = exit_code 2 } {}
    ( page_case_ledger_print_summary ledger )
    ? != ( page_case_ledger_failed ledger ) 0 { = exit_code 3 } {}
    ( page_case_ledger_free ledger )
    ^ exit_code
}
