// nurl-db/src/page_engine.nu — experimental v2 page engine placeholder.
//
// Unit 1 wires an explicit selector without changing the legacy engine.
// Later units replace this placeholder with the real page-backed engine.

$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_cache.nu`

@ page_engine_default_page_size → i {
    ^ ( page_default_size )
}

@ page_engine_unavailable_error → NurlDbErr {
    ^ @ NurlDbErr { DbEngineUnavailable }
}
