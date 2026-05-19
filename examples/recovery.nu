$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`

@ main → i {
    : EnvConfig cfg ( env_config_default `recovery-example.ndb.env` )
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
                    : ( Vec u ) key ( bytes_from_str `hello` )
                    : ( Vec u ) value ( bytes_from_str `world` )
                    : !v NurlDbErr put_r ( database_put db key value )
                    ?? put_r { T _ → {} F _ → {} }
                    : !i NurlDbErr cp_r ( env_checkpoint env )
                    ?? cp_r {
                        T lsn → {
                            ( nurl_print `checkpoint lsn ` )
                            ( nurl_print ( nurl_str_int lsn ) )
                            ( nurl_print `\n` )
                        }
                        F e → {
                            ( nurl_print `checkpoint failed: ` )
                            ( nurl_print ( ndb_err_msg e ) )
                            ( nurl_print `\n` )
                        }
                    }
                    ( vec_free [u] key )
                    ( vec_free [u] value )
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
    : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_home `recovery-example.ndb.env` )
    ?? info_r {
        T info → {
            ( nurl_print `latest checkpoint ` )
            ( nurl_print ( nurl_str_int . info latest_checkpoint_lsn ) )
            ( nurl_print `\n` )
        }
        F e → {
            ( nurl_print `inspect failed: ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }
    ( env_config_free cfg )
    ^ 0
}
