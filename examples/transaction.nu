$ `nurl-db/src/db.nu`

@ print_str Database db s key s label → v {
    ( nurl_print label )
    ( nurl_print `=` )
    : ?String got ( database_get_str db key )
    ?? got {
        T value → {
            ( nurl_print ( string_data value ) )
            ( string_free value )
        }
        F empty → {
            ( string_free empty )
            ( nurl_print `none` )
        }
    }
    ( nurl_print `\n` )
}

@ main → i {
    : EnvConfig cfg ( env_config_default `transaction-example.ndb.env` )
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
                    : !b NurlDbErr clear_r ( database_delete_str db `aborted` )
                    ?? clear_r { T _ → {} F _ → {} }
                    : !Transaction NurlDbErr tx1_r ( transaction_begin env )
                    ?? tx1_r {
                        T tx1 → {
                            : !v NurlDbErr put1 ( transaction_put_str tx1 db `committed` `yes` )
                            ?? put1 { T _ → {} F _ → {} }
                            : !v NurlDbErr commit1 ( transaction_commit tx1 )
                            ?? commit1 { T _ → {} F _ → {} }
                            ( transaction_free tx1 )
                        }
                        F _ → {}
                    }
                    : !Transaction NurlDbErr tx2_r ( transaction_begin env )
                    ?? tx2_r {
                        T tx2 → {
                            : !v NurlDbErr put2 ( transaction_put_str tx2 db `aborted` `no` )
                            ?? put2 { T _ → {} F _ → {} }
                            : !v NurlDbErr abort2 ( transaction_abort tx2 )
                            ?? abort2 { T _ → {} F _ → {} }
                            ( transaction_free tx2 )
                        }
                        F _ → {}
                    }
                    ( print_str db `committed` `committed` )
                    ( print_str db `aborted` `aborted` )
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
