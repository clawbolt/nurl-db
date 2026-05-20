// nurl-db/src/config.nu — environment configuration types.

$ `stdlib/core/string.nu`

: | DurabilityPolicy {
    NoSync
    WriteNoSync
    Sync
}

: | StorageEngine {
    Legacy
    PageV2
}

: EnvConfig {
    String home
    i log_file_max
    DurabilityPolicy durability
    StorageEngine engine
    b production
}

@ nurl_db_package_version → s { ^ `0.1.0` }

@ page_v2_limited_production_profile_name → s {
    ^ `page-v2-limited-production-2026-05`
}

@ page_v2_default_candidate_profile_name → s {
    ^ `page-v2-default-candidate`
}

@ page_v2_limited_production_max_records → i { ^ 10000 }

@ page_v2_limited_production_max_key_bytes → i { ^ 256 }

@ page_v2_limited_production_max_value_bytes → i { ^ 4096 }

@ durability_name DurabilityPolicy d → s {
    ^ ?? d {
        NoSync → `no-sync`
        WriteNoSync → `write-no-sync`
        Sync → `sync`
    }
}

@ storage_engine_name StorageEngine e → s {
    ^ ?? e {
        Legacy → `legacy`
        PageV2 → `page-v2`
    }
}

@ env_config_default s home → EnvConfig {
    ^ @ EnvConfig {
        ( string_from home )
        1048576
        @ DurabilityPolicy { Sync }
        @ StorageEngine { Legacy }
        F
    }
}

@ env_config_free EnvConfig c → v {
    ( string_free . c home )
}
