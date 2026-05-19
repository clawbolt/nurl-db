// nurl-db/src/env.nu — environment and named database catalog.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`

: DbEntry {
    i id
    String name
}

: EnvState {
    EnvConfig config
    LogManager log
    ( Vec DbEntry ) catalog
    i next_db_id
}

: Environment { s ctl }

: DatabaseState {
    s env
    i id
    String name
}

: Database { s ctl }

@ __db_entry_free DbEntry e → v {
    ( string_free . e name )
}

@ __catalog_find ( Vec DbEntry ) catalog s name → ?DbEntry {
    : i n ( vec_len [DbEntry] catalog )
    : ~ i k 0
    ~ < k n {
        : ?DbEntry got ( vec_get [DbEntry] catalog k )
        ?? got {
            T e → {
                ? == ( nurl_str_eq ( string_data . e name ) name ) 1 {
                    ^ @ ?DbEntry { T e }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ ?DbEntry { F @ DbEntry { 0 ( string_new ) } }
}

@ __catalog_add ( Vec DbEntry ) catalog i id s name → v {
    : ?DbEntry existing ( __catalog_find catalog name )
    ?? existing {
        T e → {}
        F empty → {
            ( string_free . empty name )
            ( vec_push [DbEntry] catalog @ DbEntry { id ( string_from name ) } )
        }
    }
}

@ __catalog_replay *EnvState st → !v NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home ( string_data . . st config home ) )
    ?? scan_r {
        F e → ^ @ !v NurlDbErr { F e }
        T scan → {
            : i n ( vec_len [NdbRecord] . scan records )
            : ~ i k 0
            ~ < k n {
                : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
                ?? got {
                    T rec → {
                        ? == . rec kind ( ndb_record_db_create ) {
                            : ?i id_opt ( format_payload_db_create_id . rec payload )
                            : ?String name_opt ( format_payload_db_create_name . rec payload )
                            : ~ i db_id 0
                            : ~ String db_name ( string_new )
                            : ~ b ok F
                            ?? id_opt { T id → { = db_id id = ok T } F _ → {} }
                            ?? name_opt {
                                T nm → {
                                    ( string_free db_name )
                                    = db_name nm
                                }
                                F empty → ( string_free empty )
                            }
                            ? ok {
                                ( __catalog_add . st catalog db_id ( string_data db_name ) )
                                ? >= db_id . st next_db_id { = . st next_db_id + db_id 1 } {}
                            } {}
                            ( string_free db_name )
                        } {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( log_scan_result_free scan )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ __database_new s env_ctl i id s name → Database {
    : *DatabaseState db # *DatabaseState ( nurl_alloc Z DatabaseState )
    = . db env env_ctl
    = . db id id
    = . db name ( string_from name )
    ^ @ Database { # s db }
}

@ env_open EnvConfig cfg → !Environment NurlDbErr {
    : !LogManager NurlDbErr log_r ( log_open cfg )
    ?? log_r {
        F e → ^ @ !Environment NurlDbErr { F e }
        T log → {
            : *EnvState st # *EnvState ( nurl_alloc Z EnvState )
            : EnvConfig cfg_copy ( env_config_default ( string_data . cfg home ) )
            = . cfg_copy log_file_max . cfg log_file_max
            = . cfg_copy durability . cfg durability
            = . st config cfg_copy
            = . st log log
            = . st catalog ( vec_new [DbEntry] )
            = . st next_db_id 1
            : !v NurlDbErr replay_r ( __catalog_replay st )
            ?? replay_r {
                T _ → ^ @ !Environment NurlDbErr { T @ Environment { # s st } }
                F e → {
                    ( log_close log )
                    ( env_config_free . st config )
                    ( vec_free_with [DbEntry] . st catalog \ DbEntry e → v { ( __db_entry_free e ) } )
                    ( nurl_free # s st )
                    ^ @ !Environment NurlDbErr { F e }
                }
            }
        }
    }
}

@ env_close Environment env → !v NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : !v NurlDbErr close_r ( log_close . st log )
    ?? close_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            ( env_config_free . st config )
            ( vec_free_with [DbEntry] . st catalog \ DbEntry e → v { ( __db_entry_free e ) } )
            ( nurl_free . env ctl )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ env_open_database Environment env s name → !Database NurlDbErr {
    : *EnvState st # *EnvState . env ctl
    : ?DbEntry found ( __catalog_find . st catalog name )
    ?? found {
        T e → ^ @ !Database NurlDbErr { T ( __database_new . env ctl . e id ( string_data . e name ) ) }
        F empty → {
            ( string_free . empty name )
            : i id . st next_db_id
            : ( Vec u ) payload ( format_payload_db_create id name )
            : !i NurlDbErr append_r ( log_append_record . st log ( ndb_record_db_create ) 0 id payload )
            ( vec_free [u] payload )
            ?? append_r {
                F e → ^ @ !Database NurlDbErr { F e }
                T _ → {
                    ( __catalog_add . st catalog id name )
                    = . st next_db_id + . st next_db_id 1
                    ^ @ !Database NurlDbErr { T ( __database_new . env ctl id name ) }
                }
            }
        }
    }
}

@ database_id Database db → i {
    : *DatabaseState st # *DatabaseState . db ctl
    ^ . st id
}

@ database_free Database db → v {
    : *DatabaseState st # *DatabaseState . db ctl
    ( string_free . st name )
    ( nurl_free . db ctl )
}

@ env_database_count Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ^ ( vec_len [DbEntry] . st catalog )
}

@ env_next_lsn Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ^ ( log_next_lsn . st log )
}
