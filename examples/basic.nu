$ `nurl-db/src/db.nu`

@ main → i {
    : EnvConfig cfg ( env_config_default `example.ndb.env` )
    : !Environment NurlDbErr opened ( env_open cfg )
    ?? opened {
        F e → {
            ( nurl_print `open failed: ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
        T env → {
            : !Database NurlDbErr db_r ( env_open_database env `main` )
            ?? db_r {
                T db → {
                    ( nurl_print `opened database id ` )
                    ( nurl_print ( nurl_str_int ( database_id db ) ) )
                    ( nurl_print `\n` )
                    ( database_free db )
                }
                F e → {
                    ( nurl_print `database open failed: ` )
                    ( nurl_print ( ndb_err_msg e ) )
                    ( nurl_print `\n` )
                }
            }
            : !v NurlDbErr closed ( env_close env )
            ?? closed { T _ → {} F _ → {} }
        }
    }
    ( env_config_free cfg )
    ^ 0
}
