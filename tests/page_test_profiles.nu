// nurl-db/tests/page_test_profiles.nu - shared PageV2 coverage profile helpers.

@ page_test_profile_fast → i { ^ 1 }
@ page_test_profile_extended → i { ^ 2 }
@ page_test_profile_release → i { ^ 3 }
@ page_test_profile_soak → i { ^ 4 }

@ page_test_category_logical → i { ^ 0 }
@ page_test_category_deterministic → i { ^ 1 }
@ page_test_category_fault → i { ^ 2 }
@ page_test_category_crash → i { ^ 3 }
@ page_test_category_corruption → i { ^ 4 }
@ page_test_category_ops → i { ^ 5 }
@ page_test_category_regression → i { ^ 6 }
@ page_test_category_count → i { ^ 7 }

@ page_test_profile_from_name s name → i {
    ? == ( nurl_str_eq name `extended` ) 1 { ^ ( page_test_profile_extended ) } {}
    ? == ( nurl_str_eq name `release` ) 1 { ^ ( page_test_profile_release ) } {}
    ? == ( nurl_str_eq name `soak` ) 1 { ^ ( page_test_profile_soak ) } {}
    ^ ( page_test_profile_fast )
}

@ page_test_profile_name i profile → s {
    ? == profile ( page_test_profile_extended ) { ^ `extended` } {}
    ? == profile ( page_test_profile_release ) { ^ `release` } {}
    ? == profile ( page_test_profile_soak ) { ^ `soak` } {}
    ^ `fast`
}

@ page_test_profile_runs_crash_phase i profile → b {
    ? == profile ( page_test_profile_extended ) { ^ T } {}
    ? == profile ( page_test_profile_release ) { ^ T } {}
    ? == profile ( page_test_profile_soak ) { ^ T } {}
    ^ F
}

@ page_test_profile_runs_benchmark_phase i profile → b {
    ? == profile ( page_test_profile_release ) { ^ T } {}
    ^ F
}

@ page_test_profile_total_floor i profile → i {
    ? == profile ( page_test_profile_release ) { ^ 4200 } {}
    ? == profile ( page_test_profile_soak ) { ^ 1000 } {}
    ? == profile ( page_test_profile_extended ) { ^ 400 } {}
    ^ 1
}

@ page_test_category_name i category → s {
    ? == category ( page_test_category_logical ) { ^ `logical` } {}
    ? == category ( page_test_category_deterministic ) { ^ `deterministic` } {}
    ? == category ( page_test_category_fault ) { ^ `fault` } {}
    ? == category ( page_test_category_crash ) { ^ `crash` } {}
    ? == category ( page_test_category_corruption ) { ^ `corruption` } {}
    ? == category ( page_test_category_ops ) { ^ `ops` } {}
    ? == category ( page_test_category_regression ) { ^ `regression` } {}
    ^ `unknown`
}

@ __page_test_release_category_floor i category → i {
    ? == category ( page_test_category_logical ) { ^ 1050 } {}
    ? == category ( page_test_category_deterministic ) { ^ 840 } {}
    ? == category ( page_test_category_fault ) { ^ 630 } {}
    ? == category ( page_test_category_crash ) { ^ 630 } {}
    ? == category ( page_test_category_corruption ) { ^ 420 } {}
    ? == category ( page_test_category_ops ) { ^ 420 } {}
    ? == category ( page_test_category_regression ) { ^ 210 } {}
    ^ 0
}

@ page_test_category_floor i profile i category → i {
    ? == profile ( page_test_profile_release ) { ^ ( __page_test_release_category_floor category ) } {}
    ? == profile ( page_test_profile_soak ) {
        ? == category ( page_test_category_logical ) { ^ 250 } {}
        ? == category ( page_test_category_crash ) { ^ 250 } {}
        ? == category ( page_test_category_regression ) { ^ 50 } {}
        ^ 0
    } {}
    ? == profile ( page_test_profile_extended ) {
        ? == category ( page_test_category_logical ) { ^ 100 } {}
        ? == category ( page_test_category_deterministic ) { ^ 80 } {}
        ? == category ( page_test_category_fault ) { ^ 60 } {}
        ? == category ( page_test_category_crash ) { ^ 60 } {}
        ? == category ( page_test_category_corruption ) { ^ 40 } {}
        ? == category ( page_test_category_ops ) { ^ 40 } {}
        ? == category ( page_test_category_regression ) { ^ 20 } {}
        ^ 0
    } {}
    ^ 0
}
