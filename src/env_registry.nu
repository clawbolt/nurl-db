// nurl-db/src/env_registry.nu — process-local environment open registry.

$ `nurl-db/src/errors.nu`

: ~ s __env_open_registry ``
: ~ i __env_open_registry_count 0
: ~ i __env_open_registry_cap 0

@ __env_home_copy s home → s {
    : i n ( nurl_str_len home )
    : s copy ( nurl_alloc + n 1 )
    ? == # i copy 0 { ^ copy } {}
    : *u src # *u home
    : *u dst # *u copy
    ? > n 0 { ( nurl_memcpy dst src n ) } {}
    : u zero # u 0
    = . dst n zero
    ^ copy
}

@ __env_registry_ensure_cap → b {
    ? == __env_open_registry_cap 0 {
        = __env_open_registry_cap 8
        = __env_open_registry ( nurl_zalloc * __env_open_registry_cap 8 )
        ^ != # i __env_open_registry 0
    } {}
    ? < __env_open_registry_count __env_open_registry_cap {
        ^ T
    } {}
    : i new_cap * __env_open_registry_cap 2
    : s grown ( nurl_realloc __env_open_registry * new_cap 8 )
    ? == # i grown 0 { ^ F } {}
    = __env_open_registry grown
    = __env_open_registry_cap new_cap
    ^ T
}

@ __env_registry_find s home → i {
    : ~ i k 0
    ~ < k __env_open_registry_count {
        : i raw ( nurl_peek __env_open_registry * k 8 )
        ? != raw 0 {
            ? == ( nurl_str_eq # s raw home ) 1 { ^ k } {}
        } {}
        = k + k 1
    }
    ^ -1
}

@ __env_registry_register s home → !v NurlDbErr {
    ? >= ( __env_registry_find home ) 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbEnvOpen } }
    } {}
    ? ! ( __env_registry_ensure_cap ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    : s copy ( __env_home_copy home )
    ? == # i copy 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    ( nurl_poke __env_open_registry * __env_open_registry_count 8 # i copy )
    = __env_open_registry_count + __env_open_registry_count 1
    ^ @ !v NurlDbErr { T 0 }
}

@ __env_registry_unregister s home → v {
    : i idx ( __env_registry_find home )
    ? >= idx 0 {
        : i raw ( nurl_peek __env_open_registry * idx 8 )
        ? != raw 0 { ( nurl_free # s raw ) } {}
        : i last_idx - __env_open_registry_count 1
        ? != idx last_idx {
            : i last_raw ( nurl_peek __env_open_registry * last_idx 8 )
            ( nurl_poke __env_open_registry * idx 8 last_raw )
        } {}
        ( nurl_poke __env_open_registry * last_idx 8 0 )
        = __env_open_registry_count last_idx
    } {}
}

@ env_home_is_open s home → b {
    ^ >= ( __env_registry_find home ) 0
}
