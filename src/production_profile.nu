// nurl-db/src/production_profile.nu — PageV2 limited-production profile checks.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/engine.nu`
$ `nurl-db/src/errors.nu`

@ production_profile_applies EnvConfig cfg → b {
    ^ & . cfg production ( engine_is_page_v2 . cfg engine )
}

@ production_profile_check_key EnvConfig cfg ( Vec u ) key → !v NurlDbErr {
    ? ! ( production_profile_applies cfg ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    ? > ( vec_len [u] key ) ( page_v2_limited_production_max_key_bytes ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ production_profile_check_put EnvConfig cfg ( Vec u ) key ( Vec u ) value i projected_count → !v NurlDbErr {
    : !v NurlDbErr key_r ( production_profile_check_key cfg key )
    ?? key_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
    ? ! ( production_profile_applies cfg ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    ? > ( vec_len [u] value ) ( page_v2_limited_production_max_value_bytes ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ? > projected_count ( page_v2_limited_production_max_records ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}
