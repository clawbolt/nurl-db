$ `nurl-db/src/db.nu`
$ `stdlib/std/fs.nu`

@ cleanup_env_dir s dir → v {
    : ~ i k 0
    ~ < k 5 {
        : String p ( log_file_path dir k )
        ? ( file_exists ( string_data p ) ) {
            : !v IoErr _ ( file_delete ( string_data p ) )
        } {}
        ( string_free p )
        = k + k 1
    }
    ? ( file_exists dir ) {
        : !v IoErr _ ( dir_remove dir )
    } {}
}

@ main → i {
    : s dir `nurl_db_env_basic_test`
    ( cleanup_env_dir dir )
    : EnvConfig cfg ( env_config_default dir )
    = . cfg durability @ DurabilityPolicy { NoSync }

    : !Environment NurlDbErr e1r ( env_open cfg )
    ?? e1r {
        F e → { ( nurl_print `env1 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env1 → {
            ( nurl_print `env1 count ` )
            ( nurl_print ( nurl_str_int ( env_database_count env1 ) ) )
            ( nurl_print `\n` )
            : !Database NurlDbErr d1r ( env_open_database env1 `main` )
            ?? d1r {
                T db → {
                    ( nurl_print `main id ` )
                    ( nurl_print ( nurl_str_int ( database_id db ) ) )
                    ( nurl_print `\n` )
                    ( database_free db )
                }
                F e → { ( nurl_print `db1 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            ( nurl_print `env1 next ` )
            ( nurl_print ( nurl_str_int ( env_next_lsn env1 ) ) )
            ( nurl_print `\n` )
            : !Environment NurlDbErr dupr ( env_open cfg )
            ?? dupr {
                T dup → {
                    ( nurl_print `duplicate-open unexpected\n` )
                    : !v NurlDbErr dup_close ( env_close dup )
                    ?? dup_close { T _ → {} F _ → {} }
                    : !v NurlDbErr cdup ( env_close env1 )
                    ?? cdup { T _ → {} F _ → {} }
                    ( env_config_free cfg )
                    ( cleanup_env_dir dir )
                    ^ 10
                }
                F e → {
                    ( nurl_print `duplicate-open ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr c1 ( env_close env1 )
            ?? c1 { T _ → ( nurl_print `env1 close ok\n` ) F e → { ( nurl_print `env1 close err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
        }
    }

    : !Environment NurlDbErr e2r ( env_open cfg )
    ?? e2r {
        F e → { ( nurl_print `env2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T env2 → {
            ( nurl_print `env2 count ` )
            ( nurl_print ( nurl_str_int ( env_database_count env2 ) ) )
            ( nurl_print `\n` )
            : !Database NurlDbErr d2r ( env_open_database env2 `main` )
            ?? d2r {
                T db → {
                    ( nurl_print `main reopen id ` )
                    ( nurl_print ( nurl_str_int ( database_id db ) ) )
                    ( nurl_print `\n` )
                    ( database_free db )
                }
                F e → { ( nurl_print `db2 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            : !Database NurlDbErr d3r ( env_open_database env2 `other` )
            ?? d3r {
                T db → {
                    ( nurl_print `other id ` )
                    ( nurl_print ( nurl_str_int ( database_id db ) ) )
                    ( nurl_print `\n` )
                    ( database_free db )
                }
                F e → { ( nurl_print `db3 err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
            }
            ( nurl_print `env2 count after ` )
            ( nurl_print ( nurl_str_int ( env_database_count env2 ) ) )
            ( nurl_print ` next ` )
            ( nurl_print ( nurl_str_int ( env_next_lsn env2 ) ) )
            ( nurl_print `\n` )
            : !v NurlDbErr c2 ( env_close env2 )
            ?? c2 { T _ → ( nurl_print `env2 close ok\n` ) F e → { ( nurl_print `env2 close err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) } }
        }
    }

    ( env_config_free cfg )
    ( cleanup_env_dir dir )
    ^ 0
}
