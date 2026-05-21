$ `nurl-db/tests/page_crash_histories.nu`
$ `stdlib/std/int.nu`
$ `stdlib/ext/env.nu`

@ main → i {
    : ~ i seed 17
    : ~ i history 0
    : ~ i exit_code 0
    ? > ( env_args_count ) 1 {
        : String seed_arg ( env_arg 1 )
        : !i ParseErr parsed_seed ( int_parse ( string_data seed_arg ) )
        ?? parsed_seed {
            T value → = seed value
            F _ → {
                ( nurl_print `bad-seed\n` )
                = exit_code 98
            }
        }
        ( string_free seed_arg )
    } {}
    ? > ( env_args_count ) 2 {
        : String history_arg ( env_arg 2 )
        : !i ParseErr parsed_history ( int_parse ( string_data history_arg ) )
        ?? parsed_history {
            T value → = history value
            F _ → {
                ( nurl_print `bad-history\n` )
                = exit_code 99
            }
        }
        ( string_free history_arg )
    } {}
    ? == exit_code 0 {
        ( nurl_print `crash-history seed=` )
        ( nurl_print ( nurl_str_int seed ) )
        ( nurl_print ` history=` )
        ( nurl_print ( nurl_str_int history ) )
        ( nurl_print ` name=` )
        ( nurl_print ( page_crash_history_name history ) )
        ( nurl_print `\n` )
        = exit_code ( page_crash_history_run seed history )
    } {}
    ^ exit_code
}
