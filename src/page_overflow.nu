// nurl-db/src/page_overflow.nu — PageV2 overflow payload primitives.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`

pub @ __page_btree_overflow_magic_push ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 79 )
    ( vec_push [u] out # u 86 )
    ( vec_push [u] out # u 50 )
}

pub @ __page_btree_overflow_magic_ok ( Vec u ) payload → b {
    ? < ( vec_len [u] payload ) 4 { ^ F } {}
    : *u p ( vec_data [u] payload )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 79 { ^ F } {}
    ? != # i . p 2 86 { ^ F } {}
    ? != # i . p 3 50 { ^ F } {}
    ^ T
}

pub @ __page_btree_overflow_payload_capacity i page_size → i {
    : i cap ( page_payload_capacity page_size )
    ? <= cap 16 { ^ 0 } {}
    ^ - cap 16
}

pub @ __page_btree_inline_value_limit i page_size → i {
    : i cap ( page_payload_capacity page_size )
    ? < cap 96 { ^ / cap 4 } {}
    ^ / cap 3
}

pub @ __page_btree_encode_overflow_payload ( Vec u ) value i from i to i next_page_id i page_size → !( Vec u ) NurlDbErr {
    : i chunk_len - to from
    ? | < chunk_len 0 > chunk_len ( __page_btree_overflow_payload_capacity page_size ) {
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbPageTooLarge } }
    } {}
    : ( Vec u ) out ( vec_with_cap [u] + 16 chunk_len )
    ( __page_btree_overflow_magic_push out )
    ( bytes_push_u64_be out # u64 next_page_id )
    ( bytes_push_u32_be out # u32 chunk_len )
    : *u vp ( vec_data [u] value )
    : ~ i k from
    ~ < k to {
        ( vec_push [u] out . vp k )
        = k + k 1
    }
    ^ @ !( Vec u ) NurlDbErr { T out }
}

pub @ __page_btree_decode_overflow_into ( Vec u ) payload ( Vec u ) out → !i NurlDbErr {
    ? ! ( __page_btree_overflow_magic_ok payload ) {
        ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : ?u64 next_opt ( bytes_read_u64_be payload 4 )
    : ?u32 len_opt ( bytes_read_u32_be payload 12 )
    : ~ i next_page_id 0
    : ~ i chunk_len 0
    ?? next_opt { T x → = next_page_id # i x F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    ?? len_opt { T x → = chunk_len # i x F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    ? != ( vec_len [u] payload ) + 16 chunk_len {
        ^ @ !i NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    : *u p ( vec_data [u] payload )
    : ~ i k 0
    ~ < k chunk_len {
        ( vec_push [u] out . p + 16 k )
        = k + k 1
    }
    ^ @ !i NurlDbErr { T next_page_id }
}
