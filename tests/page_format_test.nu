$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_page s label Page p → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ( nurl_print ( page_kind_name . p kind ) )
    ( nurl_print ` id ` )
    ( nurl_print ( nurl_str_int . p page_id ) )
    ( nurl_print ` lsn ` )
    ( nurl_print ( nurl_str_int . p lsn ) )
    ( nurl_print ` payload ` )
    : String s1 ( bytes_to_str . p payload )
    ( nurl_print ( string_data s1 ) )
    ( string_free s1 )
    ( nurl_print `\n` )
}

@ print_page_err s label NurlDbErr e → v {
    ( nurl_print label )
    ( nurl_print ` ` )
    ( nurl_print ( ndb_err_msg e ) )
    ( nurl_print `\n` )
}

@ main → i {
    : i page_size 128
    : ( Vec u ) payload ( bytes_from_str `leaf-payload` )
    : Page p @ Page { 3 ( page_kind_leaf ) 44 payload }
    : !( Vec u ) NurlDbErr encoded_r ( page_encode p page_size )
    ?? encoded_r {
        F e → { ( nurl_print `encode err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
        T encoded → {
            ( nurl_print `encoded len ` )
            ( nurl_print ( nurl_str_int ( vec_len [u] encoded ) ) )
            ( nurl_print ` cap ` )
            ( nurl_print ( nurl_str_int ( page_payload_capacity page_size ) ) )
            ( nurl_print `\n` )

            : !Page NurlDbErr decoded ( page_decode encoded page_size )
            ?? decoded {
                T d → { ( print_page `decode` d ) ( page_free d ) }
                F e → ( print_page_err `decode` e )
            }

            : !Page NurlDbErr expected_ok ( page_decode_expected encoded page_size 3 )
            ?? expected_ok {
                T d → { ( print_page `expected` d ) ( page_free d ) }
                F e → ( print_page_err `expected` e )
            }

            : !Page NurlDbErr expected_bad ( page_decode_expected encoded page_size 4 )
            ?? expected_bad {
                T d → { ( nurl_print `id mismatch unexpected ok\n` ) ( page_free d ) }
                F e → ( print_page_err `id mismatch` e )
            }

            : ( Vec u ) bad_magic ( bytes_slice encoded 0 ( vec_len [u] encoded ) )
            ( vec_set [u] bad_magic 0 # u 88 )
            : !Page NurlDbErr bad_magic_r ( page_decode bad_magic page_size )
            ?? bad_magic_r {
                T d → { ( nurl_print `bad magic unexpected ok\n` ) ( page_free d ) }
                F e → ( print_page_err `bad magic` e )
            }

            : ( Vec u ) bad_version ( bytes_slice encoded 0 ( vec_len [u] encoded ) )
            ( vec_set [u] bad_version 5 # u 2 )
            : !Page NurlDbErr bad_version_r ( page_decode bad_version page_size )
            ?? bad_version_r {
                T d → { ( nurl_print `bad version unexpected ok\n` ) ( page_free d ) }
                F e → ( print_page_err `bad version` e )
            }

            : ( Vec u ) bad_type ( bytes_slice encoded 0 ( vec_len [u] encoded ) )
            ( vec_set [u] bad_type 7 # u 99 )
            : !Page NurlDbErr bad_type_r ( page_decode bad_type page_size )
            ?? bad_type_r {
                T d → { ( nurl_print `bad type unexpected ok\n` ) ( page_free d ) }
                F e → ( print_page_err `bad type` e )
            }

            : ( Vec u ) bad_length ( bytes_slice encoded 0 40 )
            : !Page NurlDbErr bad_length_r ( page_decode bad_length page_size )
            ?? bad_length_r {
                T d → { ( nurl_print `bad length unexpected ok\n` ) ( page_free d ) }
                F e → ( print_page_err `bad length` e )
            }

            : ( Vec u ) bad_checksum ( bytes_slice encoded 0 ( vec_len [u] encoded ) )
            ( vec_set [u] bad_checksum - ( vec_len [u] bad_checksum ) 1 # u 7 )
            : !Page NurlDbErr bad_checksum_r ( page_decode bad_checksum page_size )
            ?? bad_checksum_r {
                T d → { ( nurl_print `bad checksum unexpected ok\n` ) ( page_free d ) }
                F e → ( print_page_err `bad checksum` e )
            }

            ( vec_free [u] bad_magic )
            ( vec_free [u] bad_version )
            ( vec_free [u] bad_type )
            ( vec_free [u] bad_length )
            ( vec_free [u] bad_checksum )
            ( vec_free [u] encoded )
        }
    }

    : ( Vec u ) big ( vec_with_cap [u] 80 )
    : ~ i k 0
    ~ < k 80 {
        ( vec_push [u] big # u 1 )
        = k + k 1
    }
    : Page too_big @ Page { 9 ( page_kind_internal ) 1 big }
    : !( Vec u ) NurlDbErr too_big_r ( page_encode too_big 64 )
    ( nurl_print `too big ` )
    ?? too_big_r {
        T b → { ( nurl_print `unexpected ok\n` ) ( vec_free [u] b ) }
        F e → { ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( vec_free [u] payload )
    ( vec_free [u] big )
    ^ 0
}
