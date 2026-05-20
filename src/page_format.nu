// nurl-db/src/page_format.nu — experimental v2 fixed-page format.
//
// Layout v1:
//   0..4    magic "NDP2"
//   4..6    page format version, u16 big-endian
//   6..8    page type, u16 big-endian
//   8..16   page id, u64 big-endian
//   16..24  page LSN, u64 big-endian
//   24..28  payload length, u32 big-endian
//   28..32  checksum, u32 big-endian
//   32..N   payload bytes, then zero padding to fixed page size
//
// The checksum is package-owned and experimental: sum every byte in the
// fixed-size page modulo 2^32, excluding the checksum field itself.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`

: Page {
    i page_id
    i kind
    i lsn
    ( Vec u ) payload
}

@ page_format_version → i { ^ 1 }
@ page_default_size → i { ^ 4096 }
@ page_header_len → i { ^ 32 }

@ page_kind_leaf → i { ^ 1 }
@ page_kind_internal → i { ^ 2 }
@ page_kind_overflow → i { ^ 3 }

@ page_kind_name i kind → s {
    ? == kind ( page_kind_leaf ) { ^ `leaf` } {}
    ? == kind ( page_kind_internal ) { ^ `internal` } {}
    ? == kind ( page_kind_overflow ) { ^ `overflow` } {}
    ^ `unknown`
}

@ page_kind_valid i kind → b {
    ? == kind ( page_kind_leaf ) { ^ T } {}
    ? == kind ( page_kind_internal ) { ^ T } {}
    ? == kind ( page_kind_overflow ) { ^ T } {}
    ^ F
}

@ page_payload_capacity i page_size → i {
    ? < page_size ( page_header_len ) { ^ 0 } {}
    ^ - page_size ( page_header_len )
}

@ page_payload_empty → ( Vec u ) {
    ^ ( vec_new [u] )
}

@ page_free Page p → v {
    ( vec_free [u] . p payload )
}

@ page_clone Page p → Page {
    : i n ( vec_len [u] . p payload )
    : ( Vec u ) payload ( vec_with_cap [u] n )
    ( vec_extend [u] payload . p payload )
    ^ @ Page { . p page_id . p kind . p lsn payload }
}

@ __push_page_magic ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 68 )
    ( vec_push [u] out # u 80 )
    ( vec_push [u] out # u 50 )
}

@ __page_magic_ok ( Vec u ) data → b {
    ? < ( vec_len [u] data ) 4 { ^ F } {}
    : *u p ( vec_data [u] data )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 68 { ^ F } {}
    ? != # i . p 2 80 { ^ F } {}
    ? != # i . p 3 50 { ^ F } {}
    ^ T
}

@ __write_u32_be ( Vec u ) v i off i n → v {
    ( vec_set [u] v off # u & >> n 24 255 )
    ( vec_set [u] v + off 1 # u & >> n 16 255 )
    ( vec_set [u] v + off 2 # u & >> n 8 255 )
    ( vec_set [u] v + off 3 # u & n 255 )
}

@ __checksum_page_bytes ( Vec u ) encoded → i {
    : i n ( vec_len [u] encoded )
    : *u p ( vec_data [u] encoded )
    : ~ i sum 0
    : ~ i k 0
    ~ < k n {
        ? | < k 28 >= k 32 {
            = sum & + sum # i . p k 4294967295
        } {}
        = k + k 1
    }
    ^ sum
}

@ __padding_zero ( Vec u ) encoded i payload_len → b {
    : i start + ( page_header_len ) payload_len
    : i n ( vec_len [u] encoded )
    : *u p ( vec_data [u] encoded )
    : ~ i k start
    ~ < k n {
        ? != # i . p k 0 { ^ F } {}
        = k + k 1
    }
    ^ T
}

@ page_encode Page p i page_size → !( Vec u ) NurlDbErr {
    ? < page_size ( page_header_len ) {
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ? ! ( page_kind_valid . p kind ) {
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadPageType } }
    } {}
    : i payload_len ( vec_len [u] . p payload )
    ? > payload_len ( page_payload_capacity page_size ) {
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbPageTooLarge } }
    } {}
    : ( Vec u ) out ( vec_with_cap [u] page_size )
    ( __push_page_magic out )
    ( bytes_push_u16_be out # u16 ( page_format_version ) )
    ( bytes_push_u16_be out # u16 . p kind )
    ( bytes_push_u64_be out # u64 . p page_id )
    ( bytes_push_u64_be out # u64 . p lsn )
    ( bytes_push_u32_be out # u32 payload_len )
    ( bytes_push_u32_be out # u32 0 )
    ( vec_extend [u] out . p payload )
    ~ < ( vec_len [u] out ) page_size {
        ( vec_push [u] out # u 0 )
    }
    : i checksum ( __checksum_page_bytes out )
    ( __write_u32_be out 28 checksum )
    ^ @ !( Vec u ) NurlDbErr { T out }
}

@ page_decode ( Vec u ) encoded i page_size → !Page NurlDbErr {
    : i n ( vec_len [u] encoded )
    ? | < n ( page_header_len ) != n page_size {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ? ! ( __page_magic_ok encoded ) {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadMagic } }
    } {}

    : ?u16 version_opt ( bytes_read_u16_be encoded 4 )
    : ?u16 kind_opt ( bytes_read_u16_be encoded 6 )
    : ?u64 page_id_opt ( bytes_read_u64_be encoded 8 )
    : ?u64 lsn_opt ( bytes_read_u64_be encoded 16 )
    : ?u32 payload_len_opt ( bytes_read_u32_be encoded 24 )
    : ?u32 checksum_opt ( bytes_read_u32_be encoded 28 )
    ?? version_opt {
        F _ → ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T version → {
            ? != # i version ( page_format_version ) {
                ^ @ !Page NurlDbErr { F @ NurlDbErr { DbUnsupportedVersion } }
            } {}
        }
    }

    : ~ i kind 0
    ?? kind_opt {
        F _ → ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T x → = kind # i x
    }
    ? ! ( page_kind_valid kind ) {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadPageType } }
    } {}

    : ~ i payload_len 0
    ?? payload_len_opt {
        F _ → ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T x → = payload_len # i x
    }
    ? > payload_len ( page_payload_capacity page_size ) {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}

    : ~ i expected 0
    ?? checksum_opt {
        F _ → ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        T x → = expected # i x
    }
    : i actual ( __checksum_page_bytes encoded )
    ? != expected actual {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbChecksumMismatch } }
    } {}
    ? ! ( __padding_zero encoded payload_len ) {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}

    : ~ i page_id 0
    : ~ i lsn 0
    ?? page_id_opt { T x → = page_id # i x F _ → {} }
    ?? lsn_opt { T x → = lsn # i x F _ → {} }
    : ( Vec u ) payload ( bytes_slice encoded ( page_header_len ) + ( page_header_len ) payload_len )
    ^ @ !Page NurlDbErr { T @ Page { page_id kind lsn payload } }
}

@ page_decode_expected ( Vec u ) encoded i page_size i expected_page_id → !Page NurlDbErr {
    : !Page NurlDbErr decoded ( page_decode encoded page_size )
    ?? decoded {
        F e → ^ @ !Page NurlDbErr { F e }
        T p → {
            ? != . p page_id expected_page_id {
                ( page_free p )
                ^ @ !Page NurlDbErr { F @ NurlDbErr { DbPageIdMismatch } }
            } {}
            ^ @ !Page NurlDbErr { T p }
        }
    }
}
