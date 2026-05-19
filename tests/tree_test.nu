$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_hex ( Vec u ) bytes → v {
    : String hx ( bytes_to_hex bytes )
    ( nurl_print ( string_data hx ) )
    ( string_free hx )
}

@ print_tree_keys Tree tree → v {
    : i n ( tree_len tree )
    : ~ i k 0
    ~ < k n {
        : ?( Vec u ) key_opt ( tree_key_at tree k )
        ?? key_opt {
            T key → {
                ? > k 0 { ( nurl_print `,` ) } {}
                ( print_hex key )
                ( vec_free [u] key )
            }
            F → {}
        }
        = k + k 1
    }
    ( nurl_print `\n` )
}

@ print_get Tree tree ( Vec u ) key s label → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    : ?( Vec u ) got ( tree_get tree key )
    ?? got {
        T value → {
            ( print_hex value )
            ( vec_free [u] value )
        }
        F → ( nurl_print `none` )
    }
    ( nurl_print `\n` )
}

@ main → i {
    : Tree tree ( tree_new )
    : ( Vec u ) ka ( bytes_from_str `a` )
    : ( Vec u ) kb ( bytes_from_str `b` )
    : ( Vec u ) kc ( bytes_from_str `c` )
    : ( Vec u ) kaa ( bytes_from_str `aa` )
    : ( Vec u ) empty ( bytes_from_str `` )
    : ( Vec u ) va ( bytes_from_str `one` )
    : ( Vec u ) vb ( bytes_from_str `two` )
    : ( Vec u ) vc ( bytes_from_str `three` )
    : ( Vec u ) vaa ( bytes_from_str `double` )
    : ( Vec u ) ve ( bytes_from_str `empty` )
    : ( Vec u ) vb2 ( bytes_from_str `updated` )

    ( tree_put tree kc vc )
    ( tree_put tree ka va )
    ( tree_put tree kb vb )
    ( tree_put tree kaa vaa )
    ( tree_put tree empty ve )
    ( nurl_print `tree len ` )
    ( nurl_print ( nurl_str_int ( tree_len tree ) ) )
    ( nurl_print ` keys ` )
    ( print_tree_keys tree )

    ( print_get tree empty `get-empty` )
    ( print_get tree kb `get-b` )
    ( tree_put tree kb vb2 )
    ( print_get tree kb `get-b2` )
    : b del ( tree_delete tree kc )
    ( nurl_print `delete-c ` )
    ( nurl_print ? del `T` `F` )
    ( nurl_print ` len ` )
    ( nurl_print ( nurl_str_int ( tree_len tree ) ) )
    ( nurl_print ` keys ` )
    ( print_tree_keys tree )

    ( vec_free [u] ka )
    ( vec_free [u] kb )
    ( vec_free [u] kc )
    ( vec_free [u] kaa )
    ( vec_free [u] empty )
    ( vec_free [u] va )
    ( vec_free [u] vb )
    ( vec_free [u] vc )
    ( vec_free [u] vaa )
    ( vec_free [u] ve )
    ( vec_free [u] vb2 )
    ( tree_free tree )
    ^ 0
}
