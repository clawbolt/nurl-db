// nurl-db/tests/test_assert.nu - tiny assertion helpers that keep cases visible.

$ `nurl-db/src/db.nu`

@ test_assert b ok s label → i {
    ? ok { ^ 0 } {}
    ( nurl_print label )
    ( nurl_print ` failed\n` )
    ^ 1
}

@ test_assert_i_eq i got i want s label → i {
    ? == got want { ^ 0 } {}
    ( nurl_print label )
    ( nurl_print ` got=` )
    ( nurl_print ( nurl_str_int got ) )
    ( nurl_print ` want=` )
    ( nurl_print ( nurl_str_int want ) )
    ( nurl_print `\n` )
    ^ 1
}

@ test_assert_v_ok !v NurlDbErr result s label → i {
    ?? result {
        T _ → ^ 0
        F e → {
            ( nurl_print label )
            ( nurl_print ` ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
            ^ 1
        }
    }
}
