// nurl-db/src/page_btree_codec.nu — PageV2 B+tree payload codecs.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_btree_types.nu`

pub @ __page_btree_leaf_magic_push ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 66 )
    ( vec_push [u] out # u 76 )
    ( vec_push [u] out # u 50 )
}

pub @ __page_btree_leaf_magic_ok ( Vec u ) payload → b {
    ? < ( vec_len [u] payload ) 4 { ^ F } {}
    : *u p ( vec_data [u] payload )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 66 { ^ F } {}
    ? != # i . p 2 76 { ^ F } {}
    ? != # i . p 3 50 { ^ F } {}
    ^ T
}

pub @ __page_btree_lower_bound ( Vec PageBtreeEntry ) entries ( Vec u ) key → i {
    : i n ( vec_len [PageBtreeEntry] entries )
    : ~ i k 0
    ~ < k n {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries k )
        ?? got {
            T e → {
                ? >= ( __page_bytes_cmp . e key key ) 0 { ^ k } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ n
}

pub @ __page_btree_entries_put ( Vec PageBtreeEntry ) entries ( Vec u ) key ( Vec u ) value → v {
    : i idx ( __page_btree_lower_bound entries key )
    : b replace F
    ? < idx ( vec_len [PageBtreeEntry] entries ) {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries idx )
        ?? got {
            T e → ? == ( __page_bytes_cmp . e key key ) 0 { = replace T } {}
            F _ → {}
        }
    } {}
    ? replace {
        : ?PageBtreeEntry old ( vec_remove [PageBtreeEntry] entries idx )
        ?? old { T e → ( page_btree_entry_free e ) F _ → {} }
    } {}
    : PageBtreeEntry fresh @ PageBtreeEntry { ( __page_bytes_clone key ) ( __page_bytes_clone value ) }
    : b _ ( vec_insert [PageBtreeEntry] entries idx fresh )
}

pub @ __page_btree_entries_delete ( Vec PageBtreeEntry ) entries ( Vec u ) key → b {
    : i idx ( __page_btree_lower_bound entries key )
    ? < idx ( vec_len [PageBtreeEntry] entries ) {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries idx )
        ?? got {
            T e → {
                ? == ( __page_bytes_cmp . e key key ) 0 {
                    : ?PageBtreeEntry old ( vec_remove [PageBtreeEntry] entries idx )
                    ?? old { T r → ( page_btree_entry_free r ) F _ → {} }
                    ^ T
                } {}
            }
            F _ → {}
        }
    } {}
    ^ F
}

pub @ __page_btree_encode_leaf ( Vec PageBtreeEntry ) entries i from i to i page_size → !( Vec u ) NurlDbErr {
    : ( Vec u ) out ( vec_with_cap [u] 64 )
    : i count - to from
    ( bytes_push_u32_be out # u32 count )
    : ~ i k from
    ~ < k to {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries k )
        ?? got {
            T e → {
                : i kn ( vec_len [u] . e key )
                : i vn ( vec_len [u] . e value )
                ( bytes_push_u32_be out # u32 kn )
                ( vec_extend [u] out . e key )
                ( bytes_push_u32_be out # u32 vn )
                ( vec_extend [u] out . e value )
            }
            F _ → {}
        }
        = k + k 1
    }
    ? > ( vec_len [u] out ) ( page_payload_capacity page_size ) {
        ( vec_free [u] out )
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbPageTooLarge } }
    } {}
    ^ @ !( Vec u ) NurlDbErr { T out }
}

pub @ __page_btree_internal_payload_len ( Vec PageBtreeChild ) children → i {
    ^ ( __page_btree_internal_payload_range_len children 0 ( vec_len [PageBtreeChild] children ) )
}

pub @ __page_btree_internal_payload_range_len ( Vec PageBtreeChild ) children i from i to → i {
    : ~ i out 4
    : ~ i k from
    ~ < k to {
        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
        ?? got {
            T child → {
                = out + out 12
                = out + out ( vec_len [u] . child first_key )
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ out
}

pub @ __page_btree_internal_payload_fits ( Vec PageBtreeChild ) children i page_size → b {
    ^ <= ( __page_btree_internal_payload_len children ) ( page_payload_capacity page_size )
}

pub @ __page_btree_internal_payload_range_fits ( Vec PageBtreeChild ) children i from i to i page_size → b {
    ? | <= to from <= from -1 {
        ^ F
    } {}
    ^ <= ( __page_btree_internal_payload_range_len children from to ) ( page_payload_capacity page_size )
}

pub @ __page_btree_decode_leaf_into ( Vec u ) payload ( Vec PageBtreeEntry ) out → !v NurlDbErr {
    : ?u32 count_opt ( bytes_read_u32_be payload 0 )
    : ~ i count 0
    ?? count_opt {
        T x → = count # i x
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
    : ~ i off 4
    : ~ i k 0
    ~ < k count {
        : ?u32 kn_opt ( bytes_read_u32_be payload off )
        : ~ i kn 0
        ?? kn_opt { T x → = kn # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        = off + off 4
        ? > + off kn ( vec_len [u] payload ) { ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } } } {}
        : ( Vec u ) key ( bytes_slice payload off + off kn )
        = off + off kn
        : ?u32 vn_opt ( bytes_read_u32_be payload off )
        : ~ i vn 0
        ?? vn_opt { T x → = vn # i x F _ → { ( vec_free [u] key ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
        = off + off 4
        ? > + off vn ( vec_len [u] payload ) {
            ( vec_free [u] key )
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
        } {}
        : ( Vec u ) value ( bytes_slice payload off + off vn )
        = off + off vn
        ( vec_push [PageBtreeEntry] out @ PageBtreeEntry { key value } )
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

pub @ __page_btree_leaf_first_key_from_payload ( Vec u ) payload → !( Vec u ) NurlDbErr {
    ? ! ( __page_btree_leaf_magic_ok payload ) {
        : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
        : !v NurlDbErr dec ( __page_btree_decode_leaf_into payload entries )
        ?? dec {
            F e → {
                ( __page_btree_entries_free entries )
                ^ @ !( Vec u ) NurlDbErr { F e }
            }
            T _ → {}
        }
        ? == ( vec_len [PageBtreeEntry] entries ) 0 {
            ( __page_btree_entries_free entries )
            ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        } {}
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries 0 )
        ?? got {
            T e → {
                : ( Vec u ) out ( __page_bytes_clone . e key )
                ( __page_btree_entries_free entries )
                ^ @ !( Vec u ) NurlDbErr { T out }
            }
            F _ → {}
        }
        ( __page_btree_entries_free entries )
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : ?u32 count_opt ( bytes_read_u32_be payload 4 )
    : ~ i count 0
    ?? count_opt { T x → = count # i x F _ → ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    ? <= count 0 { ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : ?u32 kn_opt ( bytes_read_u32_be payload 8 )
    : ~ i kn 0
    ?? kn_opt { T x → = kn # i x F _ → ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    ? > + 12 kn ( vec_len [u] payload ) {
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !( Vec u ) NurlDbErr { T ( bytes_slice payload 12 + 12 kn ) }
}

pub @ __page_btree_encode_internal ( Vec PageBtreeChild ) children i page_size → !( Vec u ) NurlDbErr {
    ^ ( __page_btree_encode_internal_range children 0 ( vec_len [PageBtreeChild] children ) page_size )
}

pub @ __page_btree_encode_internal_range ( Vec PageBtreeChild ) children i from i to i page_size → !( Vec u ) NurlDbErr {
    : ( Vec u ) out ( vec_with_cap [u] 64 )
    : i count - to from
    ( bytes_push_u32_be out # u32 count )
    : ~ i k from
    ~ < k to {
        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
        ?? got {
            T child → {
                : i kn ( vec_len [u] . child first_key )
                ( bytes_push_u64_be out # u64 . child page_id )
                ( bytes_push_u32_be out # u32 kn )
                ( vec_extend [u] out . child first_key )
            }
            F _ → {}
        }
        = k + k 1
    }
    ? > ( vec_len [u] out ) ( page_payload_capacity page_size ) {
        ( vec_free [u] out )
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbPageTooLarge } }
    } {}
    ^ @ !( Vec u ) NurlDbErr { T out }
}

pub @ __page_btree_decode_internal ( Vec u ) payload → !( Vec PageBtreeChild ) NurlDbErr {
    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : ?u32 count_opt ( bytes_read_u32_be payload 0 )
    : ~ i count 0
    ?? count_opt {
        T x → = count # i x
        F _ → ^ @ !( Vec PageBtreeChild ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
    : ~ i off 4
    : ~ i k 0
    ~ < k count {
        : ?u64 page_id_opt ( bytes_read_u64_be payload off )
        : ~ i page_id 0
        ?? page_id_opt { T x → = page_id # i x F _ → { ( __page_btree_children_free children ) ^ @ !( Vec PageBtreeChild ) NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
        = off + off 8
        : ?u32 kn_opt ( bytes_read_u32_be payload off )
        : ~ i kn 0
        ?? kn_opt { T x → = kn # i x F _ → { ( __page_btree_children_free children ) ^ @ !( Vec PageBtreeChild ) NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
        = off + off 4
        ? > + off kn ( vec_len [u] payload ) {
            ( __page_btree_children_free children )
            ^ @ !( Vec PageBtreeChild ) NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
        } {}
        : ( Vec u ) first_key ( bytes_slice payload off + off kn )
        = off + off kn
        ( vec_push [PageBtreeChild] children @ PageBtreeChild { page_id first_key } )
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ( __page_btree_children_free children )
        ^ @ !( Vec PageBtreeChild ) NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !( Vec PageBtreeChild ) NurlDbErr { T children }
}
