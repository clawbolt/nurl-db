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
                    : !v NurlDbErr put_r ( database_put_str db `hello` `world` )
                    ?? put_r { T _ → {} F _ → {} }
                    : ?String got ( database_get_str db `hello` )
                    ?? got {
                        T value → {
                            ( nurl_print `hello=` )
                            ( nurl_print ( string_data value ) )
                            ( nurl_print `\n` )
                            ( string_free value )
                        }
                        F empty → {
                            ( string_free empty )
                            ( nurl_print `hello=none\n` )
                        }
                    }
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
