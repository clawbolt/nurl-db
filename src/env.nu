// nurl-db/src/env.nu — environment and named database catalog.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/tree.nu`

: DbEntry {
    i id
    String name
}

: DbStore {
    i id
    Tree tree
}

: EnvState {
    EnvConfig config
    LogManager log
    ( Vec DbEntry ) catalog
    ( Vec DbStore ) stores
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

@ __db_store_free DbStore s → v {
    ( tree_free . s tree )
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

@ __store_find ( Vec DbStore ) stores i id → ?Tree {
    : i n ( vec_len [DbStore] stores )
    : ~ i k 0
    ~ < k n {
        : ?DbStore got ( vec_get [DbStore] stores k )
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

@ __store_ensure ( Vec DbStore ) stores i id → Tree {
    : ?Tree existing ( __store_find stores id )
    ?? existing {
        T tree → ^ tree
        F empty → {
            : Tree tree ( tree_new )
            ( vec_push [DbStore] stores @ DbStore { id tree } )
            ^ tree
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
                            : ~ b ok_id F
                            : ~ b ok_name F
                            ?? id_opt { T id → { = db_id id = ok_id T } F _ → {} }
                            ?? name_opt {
                                T nm → {
                                    ( string_free db_name )
                                    = db_name nm
                                    = ok_name T
                                }
                                F empty → ( string_free empty )
                            }
                            ? & ok_id ok_name {
                                ( __catalog_add . st catalog db_id ( string_data db_name ) )
                                : Tree _ ( __store_ensure . st stores db_id )
                                ? >= db_id . st next_db_id { = . st next_db_id + db_id 1 } {}
                            } {
                                ( string_free db_name )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            }
                            ( string_free db_name )
                        } {}
                        ? == . rec kind ( ndb_record_put ) {
                            : ?Tree tree_opt ( __store_find . st stores . rec db_id )
                            ?? tree_opt {
                                T tree → {
                                    : ?( Vec u ) key_opt ( format_payload_put_key . rec payload )
                                    : ?( Vec u ) value_opt ( format_payload_put_value . rec payload )
                                    : ~ b ok F
                                    ?? key_opt {
                                        T key → {
                                            ?? value_opt {
                                                T value → {
                                                    ( tree_put tree key value )
                                                    ( vec_free [u] value )
                                                    = ok T
                                                }
                                                F empty_v → ( vec_free [u] empty_v )
                                            }
                                            ( vec_free [u] key )
                                        }
                                        F empty_k → {
                                            ( vec_free [u] empty_k )
                                            ?? value_opt {
                                                T value → ( vec_free [u] value )
                                                F empty_v → ( vec_free [u] empty_v )
                                            }
                                        }
                                    }
                                    ? ! ok { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
                                }
                                F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            }
                        } {}
                        ? == . rec kind ( ndb_record_delete ) {
                            : ?Tree tree_opt ( __store_find . st stores . rec db_id )
                            ?? tree_opt {
                                T tree → {
                                    : ?( Vec u ) key_opt ( format_payload_delete_key . rec payload )
                                    ?? key_opt {
                                        T key → {
                                            : b _ ( tree_delete tree key )
                                            ( vec_free [u] key )
                                        }
                                        F empty_k → {
                                            ( vec_free [u] empty_k )
                                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                        }
                                    }
                                }
                                F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            }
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
            = . st stores ( vec_new [DbStore] )
            = . st next_db_id 1
            : !v NurlDbErr replay_r ( __catalog_replay st )
            ?? replay_r {
                T _ → ^ @ !Environment NurlDbErr { T @ Environment { # s st } }
                F e → {
                    ( log_close log )
                    ( env_config_free . st config )
                    ( vec_free_with [DbEntry] . st catalog \ DbEntry e → v { ( __db_entry_free e ) } )
                    ( vec_free_with [DbStore] . st stores \ DbStore s → v { ( __db_store_free s ) } )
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
            ( vec_free_with [DbStore] . st stores \ DbStore s → v { ( __db_store_free s ) } )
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
                    : Tree _ ( __store_ensure . st stores id )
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

@ __database_tree Database db → ?Tree {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    ^ ( __store_find . env stores . dbs id )
}

@ database_put Database db ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    : ( Vec u ) payload ( format_payload_put key value )
    : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_put ) 0 . dbs id payload )
    ( vec_free [u] payload )
    ?? append_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : ?Tree tree_opt ( __store_find . env stores . dbs id )
            ?? tree_opt {
                T tree → {
                    ( tree_put tree key value )
                    ^ @ !v NurlDbErr { T 0 }
                }
                F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
    }
}

@ database_get Database db ( Vec u ) key → ?( Vec u ) {
    : ?Tree tree_opt ( __database_tree db )
    ?? tree_opt {
        T tree → ^ ( tree_get tree key )
        F _ → {}
    }
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ database_delete Database db ( Vec u ) key → !b NurlDbErr {
    : *DatabaseState dbs # *DatabaseState . db ctl
    : *EnvState env # *EnvState . dbs env
    : ( Vec u ) payload ( format_payload_delete key )
    : !i NurlDbErr append_r ( log_append_record . env log ( ndb_record_delete ) 0 . dbs id payload )
    ( vec_free [u] payload )
    ?? append_r {
        F e → ^ @ !b NurlDbErr { F e }
        T _ → {
            : ?Tree tree_opt ( __store_find . env stores . dbs id )
            ?? tree_opt {
                T tree → ^ @ !b NurlDbErr { T ( tree_delete tree key ) }
                F _ → ^ @ !b NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
    }
}

@ database_count Database db → i {
    : ?Tree tree_opt ( __database_tree db )
    ?? tree_opt {
        T tree → ^ ( tree_len tree )
        F _ → {}
    }
    ^ 0
}

@ env_database_count Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ^ ( vec_len [DbEntry] . st catalog )
}

@ env_next_lsn Environment env → i {
    : *EnvState st # *EnvState . env ctl
    ^ ( log_next_lsn . st log )
}
