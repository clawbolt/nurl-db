// nurl-db/src/format.nu — clean-room binary log record format.
//
// Layout v1:
//   0..4   magic "NDB1"
//   4..6   format version, u16 big-endian
//   6..8   record type, u16 big-endian
//   8..16  LSN, u64 big-endian
//   16..24 transaction id, u64 big-endian
//   24..32 database id, u64 big-endian
//   32..36 payload length, u32 big-endian
//   36..40 checksum, u32 big-endian
//   40..N  payload bytes
//
// The checksum is a simple package-owned v1 checksum: sum every byte in
// the header prefix and payload modulo 2^32. It is deliberately not a
// Berkeley DB checksum or file format.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`

: NdbRecord {
    i kind
    i lsn
    i txn_id
    i db_id
    ( Vec u ) payload
}

@ ndb_format_version → i { ^ 1 }
@ ndb_header_len → i { ^ 40 }

@ ndb_record_put → i { ^ 1 }
@ ndb_record_delete → i { ^ 2 }
@ ndb_record_checkpoint → i { ^ 3 }
@ ndb_record_commit → i { ^ 4 }
@ ndb_record_abort → i { ^ 5 }
@ ndb_record_db_create → i { ^ 6 }
@ ndb_record_db_delete → i { ^ 7 }
@ ndb_record_txn_begin → i { ^ 8 }
@ ndb_record_page_checkpoint → i { ^ 9 }

@ ndb_record_type_name i kind → s {
    ? == kind ( ndb_record_put ) { ^ `put` } {}
    ? == kind ( ndb_record_delete ) { ^ `delete` } {}
    ? == kind ( ndb_record_checkpoint ) { ^ `checkpoint` } {}
    ? == kind ( ndb_record_commit ) { ^ `commit` } {}
    ? == kind ( ndb_record_abort ) { ^ `abort` } {}
    ? == kind ( ndb_record_db_create ) { ^ `db-create` } {}
    ? == kind ( ndb_record_db_delete ) { ^ `db-delete` } {}
    ? == kind ( ndb_record_txn_begin ) { ^ `txn-begin` } {}
    ? == kind ( ndb_record_page_checkpoint ) { ^ `page-checkpoint` } {}
    ^ `unknown`
}

@ ndb_record_type_valid i kind → b {
    ? == kind ( ndb_record_put ) { ^ T } {}
    ? == kind ( ndb_record_delete ) { ^ T } {}
    ? == kind ( ndb_record_checkpoint ) { ^ T } {}
    ? == kind ( ndb_record_commit ) { ^ T } {}
    ? == kind ( ndb_record_abort ) { ^ T } {}
    ? == kind ( ndb_record_db_create ) { ^ T } {}
    ? == kind ( ndb_record_db_delete ) { ^ T } {}
    ? == kind ( ndb_record_txn_begin ) { ^ T } {}
    ? == kind ( ndb_record_page_checkpoint ) { ^ T } {}
    ^ F
}

@ ndb_record_free NdbRecord r → v {
    ( vec_free [u] . r payload )
}

@ __push_magic ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 68 )
    ( vec_push [u] out # u 66 )
    ( vec_push [u] out # u 49 )
}

@ __magic_ok ( Vec u ) data → b {
    ? < ( vec_len [u] data ) 4 { ^ F } {}
    : *u p ( vec_data [u] data )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 68 { ^ F } {}
    ? != # i . p 2 66 { ^ F } {}
    ? != # i . p 3 49 { ^ F } {}
    ^ T
}

@ __checksum_range ( Vec u ) data i from i to → i {
    : i n ( vec_len [u] data )
    : ~ i lo from
    : ~ i hi to
    ? < lo 0 { = lo 0 } {}
    ? > hi n { = hi n } {}
    : *u p ( vec_data [u] data )
    : ~ i sum 0
    : ~ i k lo
    ~ < k hi {
        = sum & + sum # i . p k 4294967295
        = k + k 1
    }
    ^ sum
}

@ __checksum_parts ( Vec u ) header_prefix ( Vec u ) payload → i {
    : i a ( __checksum_range header_prefix 0 ( vec_len [u] header_prefix ) )
    : i b ( __checksum_range payload 0 ( vec_len [u] payload ) )
    ^ & + a b 4294967295
}

@ __checksum_record_bytes ( Vec u ) encoded → i {
    : i n ( vec_len [u] encoded )
    : *u p ( vec_data [u] encoded )
    : ~ i sum 0
    : ~ i k 0
    ~ < k n {
        ? | < k 36 >= k 40 {
            = sum & + sum # i . p k 4294967295
        } {}
        = k + k 1
    }
    ^ sum
}

@ format_payload_empty → ( Vec u ) {
    ^ ( vec_new [u] )
}

@ format_payload_put ( Vec u ) key ( Vec u ) value → ( Vec u ) {
    : i kn ( vec_len [u] key )
    : i vn ( vec_len [u] value )
    : ( Vec u ) out ( vec_with_cap [u] + + 8 kn vn )
    ( bytes_push_u32_be out # u32 kn )
    ( vec_extend [u] out key )
    ( bytes_push_u32_be out # u32 vn )
    ( vec_extend [u] out value )
    ^ out
}

@ format_payload_delete ( Vec u ) key → ( Vec u ) {
    : i kn ( vec_len [u] key )
    : ( Vec u ) out ( vec_with_cap [u] + 4 kn )
    ( bytes_push_u32_be out # u32 kn )
    ( vec_extend [u] out key )
    ^ out
}

@ format_payload_put_key ( Vec u ) payload → ?( Vec u ) {
    : ?u32 kn_opt ( bytes_read_u32_be payload 0 )
    : ~ i kn 0
    ?? kn_opt {
        T x → = kn # i x
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    }
    ? < ( vec_len [u] payload ) + 8 kn {
        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    } {}
    : ?u32 vn_opt ( bytes_read_u32_be payload + 4 kn )
    : ~ i vn 0
    ?? vn_opt {
        T x → = vn # i x
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    }
    ? != ( vec_len [u] payload ) + + 8 kn vn {
        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    } {}
    ^ @ ?( Vec u ) { T ( bytes_slice payload 4 + 4 kn ) }
}

@ format_payload_put_value ( Vec u ) payload → ?( Vec u ) {
    : ?u32 kn_opt ( bytes_read_u32_be payload 0 )
    : ~ i kn 0
    ?? kn_opt {
        T x → = kn # i x
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    }
    ? < ( vec_len [u] payload ) + 8 kn {
        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    } {}
    : ?u32 vn_opt ( bytes_read_u32_be payload + 4 kn )
    : ~ i vn 0
    ?? vn_opt {
        T x → = vn # i x
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    }
    ? != ( vec_len [u] payload ) + + 8 kn vn {
        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    } {}
    ^ @ ?( Vec u ) { T ( bytes_slice payload + 8 kn + + 8 kn vn ) }
}

@ format_payload_delete_key ( Vec u ) payload → ?( Vec u ) {
    : ?u32 kn_opt ( bytes_read_u32_be payload 0 )
    : ~ i kn 0
    ?? kn_opt {
        T x → = kn # i x
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    }
    ? != ( vec_len [u] payload ) + 4 kn {
        ^ @ ?( Vec u ) { F ( vec_new [u] ) }
    } {}
    ^ @ ?( Vec u ) { T ( bytes_slice payload 4 + 4 kn ) }
}

@ format_payload_db_create i db_id s name → ( Vec u ) {
    : ( Vec u ) name_bytes ( bytes_from_str name )
    : i name_len ( vec_len [u] name_bytes )
    : ( Vec u ) out ( vec_with_cap [u] + 12 name_len )
    ( bytes_push_u64_be out # u64 db_id )
    ( bytes_push_u32_be out # u32 name_len )
    ( vec_extend [u] out name_bytes )
    ( vec_free [u] name_bytes )
    ^ out
}

@ format_payload_db_create_id ( Vec u ) payload → ?i {
    : ?u64 got ( bytes_read_u64_be payload 0 )
    ?? got {
        T x → ^ @ ?i { T # i x }
        F _ → ^ @ ?i { F 0 }
    }
}

@ format_payload_db_create_name ( Vec u ) payload → ?String {
    : ?u32 len_opt ( bytes_read_u32_be payload 8 )
    : ~ i name_len 0
    ?? len_opt {
        T x → = name_len # i x
        F _ → ^ @ ?String { F ( string_new ) }
    }
    ? != ( vec_len [u] payload ) + 12 name_len {
        ^ @ ?String { F ( string_new ) }
    } {}
    : ( Vec u ) slice ( bytes_slice payload 12 + 12 name_len )
    : String out ( bytes_to_str slice )
    ( vec_free [u] slice )
    ^ @ ?String { T out }
}

@ format_encode_record NdbRecord r → ( Vec u ) {
    : i payload_len ( vec_len [u] . r payload )
    : ( Vec u ) prefix ( vec_with_cap [u] 36 )
    ( __push_magic prefix )
    ( bytes_push_u16_be prefix # u16 ( ndb_format_version ) )
    ( bytes_push_u16_be prefix # u16 . r kind )
    ( bytes_push_u64_be prefix # u64 . r lsn )
    ( bytes_push_u64_be prefix # u64 . r txn_id )
    ( bytes_push_u64_be prefix # u64 . r db_id )
    ( bytes_push_u32_be prefix # u32 payload_len )
    : i checksum ( __checksum_parts prefix . r payload )
    : ( Vec u ) out ( vec_with_cap [u] + ( ndb_header_len ) payload_len )
    ( vec_extend [u] out prefix )
    ( bytes_push_u32_be out # u32 checksum )
    ( vec_extend [u] out . r payload )
    ( vec_free [u] prefix )
    ^ out
}

@ format_decode_record ( Vec u ) encoded → !NdbRecord NurlDbErr {
    : i n ( vec_len [u] encoded )
    ? < n ( ndb_header_len ) {
        ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ? ! ( __magic_ok encoded ) {
        ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbBadMagic } }
    } {}

    : ?u16 version_opt ( bytes_read_u16_be encoded 4 )
    : ?u16 kind_opt ( bytes_read_u16_be encoded 6 )
    : ?u64 lsn_opt ( bytes_read_u64_be encoded 8 )
    : ?u64 txn_opt ( bytes_read_u64_be encoded 16 )
    : ?u64 db_opt ( bytes_read_u64_be encoded 24 )
    : ?u32 payload_len_opt ( bytes_read_u32_be encoded 32 )
    : ?u32 checksum_opt ( bytes_read_u32_be encoded 36 )
    ?? version_opt {
        F _ → ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T version → {
            ? != # i version ( ndb_format_version ) {
                ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbUnsupportedVersion } }
            } {}
        }
    }
    : ~ i kind 0
    ?? kind_opt {
        F _ → ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T x → = kind # i x
    }
    ? ! ( ndb_record_type_valid kind ) {
        ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbBadRecordType } }
    } {}

    : ~ i payload_len 0
    ?? payload_len_opt {
        F _ → ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T x → = payload_len # i x
    }
    ? != n + ( ndb_header_len ) payload_len {
        ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}

    : ~ i expected 0
    ?? checksum_opt {
        F _ → ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T x → = expected # i x
    }
    : i actual ( __checksum_record_bytes encoded )
    ? != expected actual {
        ^ @ !NdbRecord NurlDbErr { F @ NurlDbErr { DbChecksumMismatch } }
    } {}

    : ~ i lsn 0
    : ~ i txn_id 0
    : ~ i db_id 0
    ?? lsn_opt { T x → = lsn # i x  F _ → {} }
    ?? txn_opt { T x → = txn_id # i x  F _ → {} }
    ?? db_opt { T x → = db_id # i x  F _ → {} }
    : ( Vec u ) payload ( bytes_slice encoded ( ndb_header_len ) n )
    ^ @ !NdbRecord NurlDbErr {
        T @ NdbRecord { kind lsn txn_id db_id payload }
    }
}
