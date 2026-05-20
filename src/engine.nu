// nurl-db/src/engine.nu — storage engine selection helpers.

$ `nurl-db/src/config.nu`

@ engine_is_legacy StorageEngine e → b {
    ^ ?? e {
        Legacy → T
        PageV2 → F
    }
}

@ engine_is_page_v2 StorageEngine e → b {
    ^ ?? e {
        Legacy → F
        PageV2 → T
    }
}
