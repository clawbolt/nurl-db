// nurl-db/src/manifest.nu — production manifest boundary.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/engine.nu`
$ `nurl-db/src/page_engine.nu`
$ `nurl-db/src/errors.nu`

@ manifest_file_path s home → String {
    ^ ( path_join home `MANIFEST` )
}

@ manifest_payload_state EnvConfig cfg s state → String {
    : String out ( string_with_cap 192 )
    ( string_push_str out `NURLDB-MANIFEST-1\n` )
    ( string_push_str out `engine=` )
    ( string_push_str out ( storage_engine_name . cfg engine ) )
    ( string_push_str out `\n` )
    ( string_push_str out `durability=` )
    ( string_push_str out ( durability_name . cfg durability ) )
    ( string_push_str out `\n` )
    ( string_push_str out `page-size=` )
    ( string_push_int out ( page_engine_default_page_size ) )
    ( string_push_str out `\n` )
    ( string_push_str out `page-file=pages-v2.ndp\n` )
    ( string_push_str out `log-magic=NDB1\n` )
    ( string_push_str out `state=` )
    ( string_push_str out state )
    ( string_push_str out `\n` )
    ^ out
}

@ manifest_identity_matches String got EnvConfig cfg → b {
    : ( Vec String ) lines ( string_split got `\n` )
    : i line_count ( vec_len [String] lines )
    : ~ b count_ok == line_count 7
    ? == line_count 8 {
        ? ( __manifest_line_matches_raw lines 7 `` ) {
            = count_ok T
        } {}
    } {}
    ? ! count_ok {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 0 `NURLDB-MANIFEST-1` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    : String engine_line ( string_new )
    ( string_push_str engine_line `engine=` )
    ( string_push_str engine_line ( storage_engine_name . cfg engine ) )
    : b engine_ok ( __manifest_line_matches_string lines 1 engine_line )
    ( string_free engine_line )
    ? ! engine_ok {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    : String durability_line ( string_new )
    ( string_push_str durability_line `durability=` )
    ( string_push_str durability_line ( durability_name . cfg durability ) )
    : b durability_ok ( __manifest_line_matches_string lines 2 durability_line )
    ( string_free durability_line )
    ? ! durability_ok {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 3 `page-size=4096` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 4 `page-file=pages-v2.ndp` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_line_matches_raw lines 5 `log-magic=NDB1` ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ? ! ( __manifest_state_line_ok lines 6 ) {
        ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
        ^ F
    } {}
    ( vec_free_with [String] lines \ String line → v { ( string_free line ) } )
    ^ T
}

@ __manifest_line_matches_raw ( Vec String ) lines i idx s expected → b {
    : ?String line_opt ( vec_get [String] lines idx )
    ?? line_opt {
        T line → ^ == ( nurl_str_eq ( string_data line ) expected ) 1
        F _ → {}
    }
    ^ F
}

@ __manifest_line_matches_string ( Vec String ) lines i idx String expected → b {
    : ?String line_opt ( vec_get [String] lines idx )
    ?? line_opt {
        T line → ^ ( string_eq line expected )
        F _ → {}
    }
    ^ F
}

@ __manifest_state_line_ok ( Vec String ) lines i idx → b {
    ^ | ( __manifest_line_matches_raw lines idx `state=clean` ) ( __manifest_line_matches_raw lines idx `state=dirty` )
}

@ manifest_page_v2_sync_identity_matches String got → b {
    : EnvConfig cfg ( env_config_default `` )
    = . cfg engine @ StorageEngine { PageV2 }
    = . cfg durability @ DurabilityPolicy { Sync }
    = . cfg production T
    : b ok ( manifest_identity_matches got cfg )
    ( env_config_free cfg )
    ^ ok
}

@ manifest_write_state EnvConfig cfg s state → !v NurlDbErr {
    ? ( fault_should_fail ( fault_manifest_write ) ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    : String path ( manifest_file_path ( string_data . cfg home ) )
    : String payload ( manifest_payload_state cfg state )
    : !v IoErr wr ( write_file ( string_data path ) ( string_data payload ) )
    ?? wr {
        F _ → {
            ( string_free path )
            ( string_free payload )
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
        }
        T _ → {
            : !v IoErr _ ( dir_sync ( string_data . cfg home ) )
            ( string_free path )
            ( string_free payload )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ manifest_validate_production_profile EnvConfig cfg → !v NurlDbErr {
    ? ! ( engine_is_page_v2 . cfg engine ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    } {}
    ?? . cfg durability {
        Sync → ^ @ !v NurlDbErr { T 0 }
        _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbProductionProfile } }
    }
}

@ manifest_validate_or_create EnvConfig cfg → !v NurlDbErr {
    : !v NurlDbErr profile_r ( manifest_validate_production_profile cfg )
    ?? profile_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : String path ( manifest_file_path ( string_data . cfg home ) )
            ? ( file_exists ( string_data path ) ) {
                : !String IoErr read_r ( read_file ( string_data path ) )
                ?? read_r {
                    F _ → {
                        ( string_free path )
                        ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
                    }
                    T got → {
                        : b same ( manifest_identity_matches got cfg )
                        ( string_free got )
                        ( string_free path )
                        ? same {
                            ^ ( manifest_write_state cfg `dirty` )
                        } {
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbManifestMismatch } }
                        }
                    }
                }
            } {
                ( string_free path )
                ^ ( manifest_write_state cfg `dirty` )
            }
        }
    }
}
