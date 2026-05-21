// nurl-db/src/legacy_engine.nu — legacy in-memory engine internals.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/tree.nu`

: LegacyDbEntry {
    i id
    String name
}

: LegacyDbStore {
    i id
    Tree tree
}

@ legacy_db_entry_free LegacyDbEntry e → v {
    ( string_free . e name )
}

@ legacy_db_store_free LegacyDbStore s → v {
    ( tree_free . s tree )
}

@ legacy_catalog_find ( Vec LegacyDbEntry ) catalog s name → ?LegacyDbEntry {
    : i n ( vec_len [LegacyDbEntry] catalog )
    : ~ i k 0
    ~ < k n {
        : ?LegacyDbEntry got ( vec_get [LegacyDbEntry] catalog k )
        ?? got {
            T e → {
                ? == ( nurl_str_eq ( string_data . e name ) name ) 1 {
                    ^ @ ?LegacyDbEntry { T e }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?LegacyDbEntry { F @ LegacyDbEntry { 0 ( string_new ) } }
}

@ legacy_catalog_find_id ( Vec LegacyDbEntry ) catalog i id → ?LegacyDbEntry {
    : i n ( vec_len [LegacyDbEntry] catalog )
    : ~ i k 0
    ~ < k n {
        : ?LegacyDbEntry got ( vec_get [LegacyDbEntry] catalog k )
        ?? got {
            T e → {
                ? == . e id id {
                    ^ @ ?LegacyDbEntry { T e }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?LegacyDbEntry { F @ LegacyDbEntry { 0 ( string_new ) } }
}

@ legacy_catalog_add ( Vec LegacyDbEntry ) catalog i id s name → !v NurlDbErr {
    : ?LegacyDbEntry existing_name ( legacy_catalog_find catalog name )
    ?? existing_name {
        T e → {
            ? != . e id id {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
        }
        F empty → ( string_free . empty name )
    }
    : ?LegacyDbEntry existing_id ( legacy_catalog_find_id catalog id )
    ?? existing_id {
        T e → {
            ? != ( nurl_str_eq ( string_data . e name ) name ) 1 {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            ^ @ !v NurlDbErr { T 0 }
        }
        F empty → ( string_free . empty name )
    }
    ( vec_push [LegacyDbEntry] catalog @ LegacyDbEntry { id ( string_from name ) } )
    ^ @ !v NurlDbErr { T 0 }
}

@ legacy_store_find ( Vec LegacyDbStore ) stores i id → ?Tree {
    : i n ( vec_len [LegacyDbStore] stores )
    : ~ i k 0
    ~ < k n {
        : ?LegacyDbStore got ( vec_get [LegacyDbStore] stores k )
        ?? got {
            T s → {
                ? == . s id id { ^ @ ?Tree { T . s tree } } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?Tree { F @ Tree { `` } }
}

@ legacy_store_ensure ( Vec LegacyDbStore ) stores i id → Tree {
    : ?Tree existing ( legacy_store_find stores id )
    ?? existing {
        T tree → ^ tree
        F empty → {
            : Tree tree ( tree_new )
            ( vec_push [LegacyDbStore] stores @ LegacyDbStore { id tree } )
            ^ tree
        }
    }
}

@ legacy_apply_put ( Vec LegacyDbStore ) stores i db_id ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : ?Tree tree_opt ( legacy_store_find stores db_id )
    ?? tree_opt {
        T tree → {
            ( tree_put tree key value )
            ^ @ !v NurlDbErr { T 0 }
        }
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

@ legacy_apply_delete ( Vec LegacyDbStore ) stores i db_id ( Vec u ) key → !b NurlDbErr {
    : ?Tree tree_opt ( legacy_store_find stores db_id )
    ?? tree_opt {
        T tree → ^ @ !b NurlDbErr { T ( tree_delete tree key ) }
        F _ → ^ @ !b NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

@ legacy_get ( Vec LegacyDbStore ) stores i db_id ( Vec u ) key → ?( Vec u ) {
    : ?Tree tree_opt ( legacy_store_find stores db_id )
    ?? tree_opt {
        T tree → ^ ( tree_get tree key )
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ legacy_count ( Vec LegacyDbStore ) stores i db_id → i {
    : ?Tree tree_opt ( legacy_store_find stores db_id )
    ?? tree_opt {
        T tree → ^ ( tree_len tree )
        F _ → {}
    }
    ^ 0
}
