// nurl-db/tests/test_env.nu - shared environment setup helpers.

$ `stdlib/std/fs.nu`
$ `nurl-db/src/db.nu`

@ test_env_cleanup_home s dir → v {
    : ~ i k 0
    ~ < k 256 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) { : !v IoErr _ ( file_delete ( string_data p ) ) } {}
        ( string_free p )
        = k + k 1
    }
    : String page_path ( page_file_path dir )
    ? ( file_exists ( string_data page_path ) ) { : !v IoErr _ ( file_delete ( string_data page_path ) ) } {}
    ( string_free page_path )
    : String manifest_path ( manifest_file_path dir )
    ? ( file_exists ( string_data manifest_path ) ) { : !v IoErr _ ( file_delete ( string_data manifest_path ) ) } {}
    ( string_free manifest_path )
    : String lock_path ( env_owner_lock_path dir )
    ? ( file_exists ( string_data lock_path ) ) { : !v IoErr _ ( dir_remove ( string_data lock_path ) ) } {}
    ( string_free lock_path )
    ? ( file_exists dir ) { : !v IoErr _ ( dir_remove dir ) } {}
}

@ test_env_page_v2_sync_config s dir → EnvConfig {
    : EnvConfig cfg ( env_config_default dir )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    ^ cfg
}

@ test_env_page_v2_production_config s dir → EnvConfig {
    : EnvConfig cfg ( test_env_page_v2_sync_config dir )
    = . cfg production T
    ^ cfg
}
