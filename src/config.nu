// nurl-db/src/config.nu — environment configuration types.

$ `stdlib/core/string.nu`

: | DurabilityPolicy {
    NoSync
    WriteNoSync
    Sync
}

: EnvConfig {
    String home
    i log_file_max
    DurabilityPolicy durability
}

@ durability_name DurabilityPolicy d → s {
    ^ ?? d {
        NoSync → `no-sync`
        WriteNoSync → `write-no-sync`
        Sync → `sync`
    }
}

@ env_config_default s home → EnvConfig {
    ^ @ EnvConfig {
        ( string_from home )
        1048576
        @ DurabilityPolicy { Sync }
    }
}

@ env_config_free EnvConfig c → v {
    ( string_free . c home )
}
