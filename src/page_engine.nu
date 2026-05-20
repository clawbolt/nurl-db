// nurl-db/src/page_engine.nu — experimental v2 page engine placeholder.
//
// Unit 1 wires an explicit selector without changing the legacy engine.
// Later units replace this placeholder with the real page-backed engine.

$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_cache.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_recovery.nu`

@ page_engine_default_page_size → i {
    ^ ( page_default_size )
}

@ page_engine_unavailable_error → NurlDbErr {
    ^ @ NurlDbErr { DbEngineUnavailable }
}

@ page_engine_recover_home s home i page_size → !PageCatalog NurlDbErr {
    ^ ( page_recover_home home page_size )
}
