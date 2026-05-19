$ `nurl-db/src/db.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/core/vec.nu`

@ print_hex ( Vec u ) bytes → v {
    : String hx ( bytes_to_hex bytes )
    ( nurl_print ( string_data hx ) )
    ( string_free hx )
}

@ main → i {
    : ( Vec u ) key ( vec_with_cap [u] 3 )
    ( vec_push [u] key # u 0 )
    ( vec_push [u] key # u 1 )
    ( vec_push [u] key # u 255 )
    : ( Vec u ) value ( bytes_from_str `value` )
    : ( Vec u ) payload ( format_payload_put key value )
    : NdbRecord rec @ NdbRecord {
        ( ndb_record_put )
        42
        7
        3
        payload
    }
    : ( Vec u ) encoded ( format_encode_record rec )
    ( nurl_print `encoded len ` )
    ( nurl_print ( nurl_str_int ( vec_len [u] encoded ) ) )
    ( nurl_print `\n` )

    : !NdbRecord NurlDbErr decoded ( format_decode_record encoded )
    ?? decoded {
        T d → {
            ( nurl_print `decode kind ` )
            ( nurl_print ( ndb_record_type_name . d kind ) )
            ( nurl_print `\n` )
            ( nurl_print `decode lsn ` )
            ( nurl_print ( nurl_str_int . d lsn ) )
            ( nurl_print ` txn ` )
            ( nurl_print ( nurl_str_int . d txn_id ) )
            ( nurl_print ` db ` )
            ( nurl_print ( nurl_str_int . d db_id ) )
            ( nurl_print `\n` )
            ( nurl_print `payload ` )
            ( print_hex . d payload )
            ( nurl_print `\n` )
            ( ndb_record_free d )
        }
        F e → {
            ( nurl_print `decode err ` )
            ( nurl_print ( ndb_err_msg e ) )
            ( nurl_print `\n` )
        }
    }

    : ( Vec u ) bad_magic ( format_encode_record rec )
    ( vec_set [u] bad_magic 0 # u 88 )
    ( nurl_print `bad magic ` )
    : !NdbRecord NurlDbErr bad_magic_r ( format_decode_record bad_magic )
    ?? bad_magic_r {
        T x → { ( nurl_print `unexpected ok\n` ) ( ndb_record_free x ) }
        F e → { ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) bad_version ( format_encode_record rec )
    ( vec_set [u] bad_version 5 # u 2 )
    ( nurl_print `bad version ` )
    : !NdbRecord NurlDbErr bad_version_r ( format_decode_record bad_version )
    ?? bad_version_r {
        T x → { ( nurl_print `unexpected ok\n` ) ( ndb_record_free x ) }
        F e → { ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) bad_length ( bytes_slice encoded 0 39 )
    ( nurl_print `bad length ` )
    : !NdbRecord NurlDbErr bad_length_r ( format_decode_record bad_length )
    ?? bad_length_r {
        T x → { ( nurl_print `unexpected ok\n` ) ( ndb_record_free x ) }
        F e → { ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) bad_checksum ( format_encode_record rec )
    ( vec_set [u] bad_checksum - ( vec_len [u] bad_checksum ) 1 # u 0 )
    ( nurl_print `bad checksum ` )
    : !NdbRecord NurlDbErr bad_checksum_r ( format_decode_record bad_checksum )
    ?? bad_checksum_r {
        T x → { ( nurl_print `unexpected ok\n` ) ( ndb_record_free x ) }
        F e → { ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : NdbRecord bad_type @ NdbRecord { 99 45 7 0 payload }
    : ( Vec u ) bad_type_bytes ( format_encode_record bad_type )
    ( nurl_print `bad type ` )
    : !NdbRecord NurlDbErr bad_type_r ( format_decode_record bad_type_bytes )
    ?? bad_type_r {
        T x → { ( nurl_print `unexpected ok\n` ) ( ndb_record_free x ) }
        F e → { ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) delete_payload ( format_payload_delete key )
    ( nurl_print `delete payload ` )
    ( print_hex delete_payload )
    ( nurl_print `\n` )

    : ( Vec u ) checkpoint_payload ( bytes_from_str `root` )
    : NdbRecord checkpoint @ NdbRecord { ( ndb_record_checkpoint ) 46 0 0 checkpoint_payload }
    : ( Vec u ) checkpoint_bytes ( format_encode_record checkpoint )
    : !NdbRecord NurlDbErr checkpoint_dec ( format_decode_record checkpoint_bytes )
    ?? checkpoint_dec {
        T c → {
            ( nurl_print `checkpoint kind ` )
            ( nurl_print ( ndb_record_type_name . c kind ) )
            ( nurl_print ` len ` )
            ( nurl_print ( nurl_str_int ( vec_len [u] . c payload ) ) )
            ( nurl_print `\n` )
            ( ndb_record_free c )
        }
        F e → { ( nurl_print `checkpoint err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) empty ( format_payload_empty )
    : NdbRecord commit @ NdbRecord { ( ndb_record_commit ) 43 7 0 empty }
    : ( Vec u ) commit_bytes ( format_encode_record commit )
    : !NdbRecord NurlDbErr commit_dec ( format_decode_record commit_bytes )
    ?? commit_dec {
        T c → {
            ( nurl_print `commit payload len ` )
            ( nurl_print ( nurl_str_int ( vec_len [u] . c payload ) ) )
            ( nurl_print `\n` )
            ( ndb_record_free c )
        }
        F e → { ( nurl_print `commit err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    : ( Vec u ) abort_payload ( format_payload_empty )
    : NdbRecord abort @ NdbRecord { ( ndb_record_abort ) 44 7 0 abort_payload }
    : ( Vec u ) abort_bytes ( format_encode_record abort )
    : !NdbRecord NurlDbErr abort_dec ( format_decode_record abort_bytes )
    ?? abort_dec {
        T a → {
            ( nurl_print `abort payload len ` )
            ( nurl_print ( nurl_str_int ( vec_len [u] . a payload ) ) )
            ( nurl_print `\n` )
            ( ndb_record_free a )
        }
        F e → { ( nurl_print `abort err ` ) ( nurl_print ( ndb_err_msg e ) ) ( nurl_print `\n` ) }
    }

    ( vec_free [u] key )
    ( vec_free [u] value )
    ( vec_free [u] payload )
    ( vec_free [u] encoded )
    ( vec_free [u] bad_magic )
    ( vec_free [u] bad_version )
    ( vec_free [u] bad_length )
    ( vec_free [u] bad_checksum )
    ( vec_free [u] bad_type_bytes )
    ( vec_free [u] delete_payload )
    ( vec_free [u] checkpoint_payload )
    ( vec_free [u] checkpoint_bytes )
    ( vec_free [u] empty )
    ( vec_free [u] commit_bytes )
    ( vec_free [u] abort_payload )
    ( vec_free [u] abort_bytes )
    ^ 0
}
