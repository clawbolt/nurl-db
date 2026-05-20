// nurl-db/src/page_btree.nu — minimal v2 page-backed ordered index.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_alloc.nu`
$ `nurl-db/src/page_cache.nu`

pub : PageBtreeEntry {
    ( Vec u ) key
    ( Vec u ) value
}

pub : PageBtreeChild {
    i page_id
    ( Vec u ) first_key
}

pub : PageBtreeOverflowRef {
    i first_page_id
    i total_len
}

: PageBtreeState {
    PageCache cache
    PageAllocator allocator
    b owns_allocator
    i root_page_id
    i next_page_id
    i page_size
}

pub : PageBtree { s ctl }

: PageBtreeCowResult {
    b found
    i page_id
    ( Vec u ) first_key
}

: PageBtreeInsertResult {
    b applied
    ( Vec PageBtreeChild ) children
}

: PageBtreeDeleteResult {
    b removed
    b pruned
    i page_id
    ( Vec u ) first_key
    ( Vec i ) retired_ids
}

pub @ __page_bytes_clone ( Vec u ) src → ( Vec u ) {
    : i n ( vec_len [u] src )
    : ( Vec u ) out ( vec_with_cap [u] n )
    ( vec_extend [u] out src )
    ^ out
}

@ __page_bytes_cmp ( Vec u ) a ( Vec u ) b → i {
    : i an ( vec_len [u] a )
    : i bn ( vec_len [u] b )
    : i n ? < an bn an bn
    : *u ap ( vec_data [u] a )
    : *u bp ( vec_data [u] b )
    : ~ i k 0
    ~ < k n {
        : i av # i . ap k
        : i bv # i . bp k
        ? < av bv { ^ -1 } {}
        ? > av bv { ^ 1 } {}
        = k + k 1
    }
    ? < an bn { ^ -1 } {}
    ? > an bn { ^ 1 } {}
    ^ 0
}

pub @ page_btree_entry_free PageBtreeEntry e → v {
    ( vec_free [u] . e key )
    ( vec_free [u] . e value )
}

@ __page_btree_child_free PageBtreeChild c → v {
    ( vec_free [u] . c first_key )
}

@ __page_btree_entry_clone PageBtreeEntry e → PageBtreeEntry {
    ^ @ PageBtreeEntry { ( __page_bytes_clone . e key ) ( __page_bytes_clone . e value ) }
}

pub @ __page_btree_entries_free ( Vec PageBtreeEntry ) entries → v {
    ( vec_free_with [PageBtreeEntry] entries \ PageBtreeEntry e → v { ( page_btree_entry_free e ) } )
}

pub @ __page_btree_children_free ( Vec PageBtreeChild ) children → v {
    ( vec_free_with [PageBtreeChild] children \ PageBtreeChild c → v { ( __page_btree_child_free c ) } )
}

@ __page_btree_cow_result_free PageBtreeCowResult r → v {
    ( vec_free [u] . r first_key )
}

@ __page_btree_cow_not_found → PageBtreeCowResult {
    ^ @ PageBtreeCowResult { F 0 ( vec_new [u] ) }
}

@ __page_btree_insert_result_free PageBtreeInsertResult r → v {
    ( __page_btree_children_free . r children )
}

@ __page_btree_insert_result_none → PageBtreeInsertResult {
    ^ @ PageBtreeInsertResult { F ( vec_new [PageBtreeChild] ) }
}

@ __page_btree_delete_result_free PageBtreeDeleteResult r → v {
    ( vec_free [u] . r first_key )
    ( vec_free [i] . r retired_ids )
}

@ __page_btree_delete_not_found → PageBtreeDeleteResult {
    ^ @ PageBtreeDeleteResult { F F 0 ( vec_new [u] ) ( vec_new [i] ) }
}

@ __page_btree_delete_pruned ( Vec i ) retired_ids → PageBtreeDeleteResult {
    ^ @ PageBtreeDeleteResult { T T 0 ( vec_new [u] ) retired_ids }
}

@ __page_btree_page_ids_single i page_id → ( Vec i ) {
    : ( Vec i ) ids ( vec_new [i] )
    ? > page_id 0 { ( vec_push [i] ids page_id ) } {}
    ^ ids
}

@ __page_btree_page_ids_append ( Vec i ) dst ( Vec i ) src → v {
    : ~ i k 0
    ~ < k ( vec_len [i] src ) {
        : ?i got ( vec_get [i] src k )
        ?? got { T page_id → ( vec_push [i] dst page_id ) F _ → {} }
        = k + k 1
    }
}

@ __page_btree_collect_subtree_page_ids PageBtree tree i page_id → !( Vec i ) NurlDbErr {
    : ( Vec i ) ids ( vec_new [i] )
    : !v NurlDbErr collect_r ( __page_btree_verify_page_ids tree page_id ids )
    ?? collect_r {
        F e → {
            ( vec_free [i] ids )
            ^ @ !( Vec i ) NurlDbErr { F e }
        }
        T _ → ^ @ !( Vec i ) NurlDbErr { T ids }
    }
}

@ __page_btree_leaf_magic_push ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 66 )
    ( vec_push [u] out # u 76 )
    ( vec_push [u] out # u 50 )
}

@ __page_btree_leaf_magic_ok ( Vec u ) payload → b {
    ? < ( vec_len [u] payload ) 4 { ^ F } {}
    : *u p ( vec_data [u] payload )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 66 { ^ F } {}
    ? != # i . p 2 76 { ^ F } {}
    ? != # i . p 3 50 { ^ F } {}
    ^ T
}

@ __page_btree_overflow_magic_push ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 79 )
    ( vec_push [u] out # u 86 )
    ( vec_push [u] out # u 50 )
}

@ __page_btree_overflow_magic_ok ( Vec u ) payload → b {
    ? < ( vec_len [u] payload ) 4 { ^ F } {}
    : *u p ( vec_data [u] payload )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 79 { ^ F } {}
    ? != # i . p 2 86 { ^ F } {}
    ? != # i . p 3 50 { ^ F } {}
    ^ T
}

@ __page_btree_overflow_payload_capacity i page_size → i {
    : i cap ( page_payload_capacity page_size )
    ? <= cap 16 { ^ 0 } {}
    ^ - cap 16
}

@ __page_btree_inline_value_limit i page_size → i {
    : i cap ( page_payload_capacity page_size )
    ? < cap 96 { ^ / cap 4 } {}
    ^ / cap 3
}

@ __page_btree_encode_overflow_payload ( Vec u ) value i from i to i next_page_id i page_size → !( Vec u ) NurlDbErr {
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

@ __page_btree_decode_overflow_into ( Vec u ) payload ( Vec u ) out → !i NurlDbErr {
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

@ __page_btree_entries_put ( Vec PageBtreeEntry ) entries ( Vec u ) key ( Vec u ) value → v {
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

@ __page_btree_entries_delete ( Vec PageBtreeEntry ) entries ( Vec u ) key → b {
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

@ __page_btree_store_overflow_value PageBtree tree ( Vec u ) value → !PageBtreeOverflowRef NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : i chunk_cap ( __page_btree_overflow_payload_capacity . st page_size )
    ? <= chunk_cap 0 {
        ^ @ !PageBtreeOverflowRef NurlDbErr { F @ NurlDbErr { DbPageTooLarge } }
    } {}
    : i total ( vec_len [u] value )
    : ( Vec i ) page_ids ( vec_new [i] )
    : ~ i off 0
    ~ < off total {
        ( vec_push [i] page_ids ( __page_btree_take_page_id tree ) )
        = off + off chunk_cap
    }
    : i count ( vec_len [i] page_ids )
    ? == count 0 {
        ( vec_free [i] page_ids )
        ^ @ !PageBtreeOverflowRef NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : ~ i k 0
    ~ < k count {
        : ?i page_opt ( vec_get [i] page_ids k )
        : ~ i page_id 0
        ?? page_opt { T id → = page_id id F _ → {} }
        : ~ i next_page_id 0
        ? < + k 1 count {
            : ?i next_opt ( vec_get [i] page_ids + k 1 )
            ?? next_opt { T id → = next_page_id id F _ → {} }
        } {}
        : i from * k chunk_cap
        : i to + from chunk_cap
        ? > to total { = to total } {}
        : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_overflow_payload value from to next_page_id . st page_size )
        ?? payload_r {
            F e → {
                ( vec_free [i] page_ids )
                ^ @ !PageBtreeOverflowRef NurlDbErr { F e }
            }
            T payload → {
                : Page overflow @ Page { page_id ( page_kind_overflow ) 0 payload }
                : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache overflow )
                ( vec_free [u] payload )
                ?? put_r {
                    F e → {
                        ( vec_free [i] page_ids )
                        ^ @ !PageBtreeOverflowRef NurlDbErr { F e }
                    }
                    T _ → {}
                }
            }
        }
        = k + k 1
    }
    : ?i first_opt ( vec_get [i] page_ids 0 )
    : ~ i first_page_id 0
    ?? first_opt { T id → = first_page_id id F _ → {} }
    ( vec_free [i] page_ids )
    ^ @ !PageBtreeOverflowRef NurlDbErr { T @ PageBtreeOverflowRef { first_page_id total } }
}

@ __page_btree_load_overflow_value PageBtree tree i first_page_id i total_len → !( Vec u ) NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec u ) out ( vec_with_cap [u] total_len )
    : ( Vec i ) seen ( vec_new [i] )
    : ~ i page_id first_page_id
    : ~ i remaining total_len
    ~ > page_id 0 {
        ? ( __page_btree_id_seen seen page_id ) {
            ( vec_free [i] seen )
            ( vec_free [u] out )
            ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        } {}
        ( vec_push [i] seen page_id )
        : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
        ?? page_r {
            F e → {
                ( vec_free [i] seen )
                ( vec_free [u] out )
                ^ @ !( Vec u ) NurlDbErr { F e }
            }
            T page → {
                ? != . page kind ( page_kind_overflow ) {
                    ( page_free page )
                    ( vec_free [i] seen )
                    ( vec_free [u] out )
                    ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadPageType } }
                } {}
                : i before ( vec_len [u] out )
                : !i NurlDbErr next_r ( __page_btree_decode_overflow_into . page payload out )
                ( page_free page )
                ?? next_r {
                    F e → {
                        ( vec_free [i] seen )
                        ( vec_free [u] out )
                        ^ @ !( Vec u ) NurlDbErr { F e }
                    }
                    T next_page_id → {
                        : i added - ( vec_len [u] out ) before
                        = remaining - remaining added
                        ? < remaining 0 {
                            ( vec_free [i] seen )
                            ( vec_free [u] out )
                            ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
                        } {}
                        = page_id next_page_id
                    }
                }
            }
        }
    }
    ( vec_free [i] seen )
    ? != ( vec_len [u] out ) total_len {
        ( vec_free [u] out )
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !( Vec u ) NurlDbErr { T out }
}

@ __page_btree_load_overflow_from_file PageBtree tree PageFile pf i first_page_id i total_len i checkpoint_lsn → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec i ) seen ( vec_new [i] )
    : ~ i page_id first_page_id
    : ~ i remaining total_len
    ~ > page_id 0 {
        ? ( __page_btree_id_seen seen page_id ) {
            ( vec_free [i] seen )
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        } {}
        ( vec_push [i] seen page_id )
        : !Page NurlDbErr page_r ( page_file_read_page pf page_id )
        ?? page_r {
            F e → {
                ( vec_free [i] seen )
                ^ @ !v NurlDbErr { F e }
            }
            T page → {
                ? > . page lsn checkpoint_lsn {
                    ( page_free page )
                    ( vec_free [i] seen )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                } {}
                ? != . page kind ( page_kind_overflow ) {
                    ( page_free page )
                    ( vec_free [i] seen )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
                } {}
                : ( Vec u ) chunk ( vec_new [u] )
                : !i NurlDbErr next_r ( __page_btree_decode_overflow_into . page payload chunk )
                : i added ( vec_len [u] chunk )
                ( vec_free [u] chunk )
                ?? next_r {
                    F e → {
                        ( page_free page )
                        ( vec_free [i] seen )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T next_page_id → {
                        : !v NurlDbErr ins ( page_cache_insert_clean . st cache page )
                        ( page_free page )
                        ?? ins {
                            F e → {
                                ( vec_free [i] seen )
                                ^ @ !v NurlDbErr { F e }
                            }
                            T _ → {}
                        }
                        = remaining - remaining added
                        ? < remaining 0 {
                            ( vec_free [i] seen )
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
                        } {}
                        = page_id next_page_id
                    }
                }
            }
        }
    }
    ( vec_free [i] seen )
    ? != remaining 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_btree_load_leaf_overflow_from_file PageBtree tree PageFile pf ( Vec u ) payload i checkpoint_lsn → !v NurlDbErr {
    ? ! ( __page_btree_leaf_magic_ok payload ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    : ?u32 count_opt ( bytes_read_u32_be payload 4 )
    : ~ i count 0
    ?? count_opt { T x → = count # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ~ i off 8
    : ~ i k 0
    ~ < k count {
        : ?u32 kn_opt ( bytes_read_u32_be payload off )
        : ~ i kn 0
        ?? kn_opt { T x → = kn # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        = off + off 4
        ? > + off kn ( vec_len [u] payload ) { ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } } } {}
        = off + off kn
        : ?u tag_opt ( vec_get [u] payload off )
        : ~ i tag 0
        ?? tag_opt { T t → = tag # i t F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        = off + off 1
        ? == tag 0 {
            : ?u32 vn_opt ( bytes_read_u32_be payload off )
            : ~ i vn 0
            ?? vn_opt { T x → = vn # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            = off + off 4
            ? > + off vn ( vec_len [u] payload ) { ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } } } {}
            = off + off vn
        } {
            ? != tag 1 { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
            : ?u32 total_opt ( bytes_read_u32_be payload off )
            : ?u64 first_opt ( bytes_read_u64_be payload + off 4 )
            : ~ i total_len 0
            : ~ i first_page_id 0
            ?? total_opt { T x → = total_len # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            ?? first_opt { T x → = first_page_id # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            = off + off 12
            : !v NurlDbErr load_r ( __page_btree_load_overflow_from_file tree pf first_page_id total_len checkpoint_lsn )
            ?? load_r {
                F e → ^ @ !v NurlDbErr { F e }
                T _ → {}
            }
        }
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_btree_encode_leaf_for_tree PageBtree tree ( Vec PageBtreeEntry ) entries i from i to → !( Vec u ) NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec u ) out ( vec_with_cap [u] 64 )
    : i count - to from
    ( __page_btree_leaf_magic_push out )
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
                ? > vn ( __page_btree_inline_value_limit . st page_size ) {
                    : !PageBtreeOverflowRef NurlDbErr ref_r ( __page_btree_store_overflow_value tree . e value )
                    ?? ref_r {
                        F err → {
                            ( vec_free [u] out )
                            ^ @ !( Vec u ) NurlDbErr { F err }
                        }
                        T ref → {
                            ( vec_push [u] out # u 1 )
                            ( bytes_push_u32_be out # u32 . ref total_len )
                            ( bytes_push_u64_be out # u64 . ref first_page_id )
                        }
                    }
                } {
                    ( vec_push [u] out # u 0 )
                    ( bytes_push_u32_be out # u32 vn )
                    ( vec_extend [u] out . e value )
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ? > ( vec_len [u] out ) ( page_payload_capacity . st page_size ) {
        ( vec_free [u] out )
        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbPageTooLarge } }
    } {}
    ^ @ !( Vec u ) NurlDbErr { T out }
}

@ __page_btree_leaf_payload_len_for_tree PageBtree tree ( Vec PageBtreeEntry ) entries → i {
    ^ ( __page_btree_leaf_payload_range_len_for_tree tree entries 0 ( vec_len [PageBtreeEntry] entries ) )
}

@ __page_btree_leaf_payload_range_len_for_tree PageBtree tree ( Vec PageBtreeEntry ) entries i from i to → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ~ i out 8
    : ~ i k from
    ~ < k to {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries k )
        ?? got {
            T e → {
                : i kn ( vec_len [u] . e key )
                : i vn ( vec_len [u] . e value )
                = out + out 4
                = out + out kn
                ? > vn ( __page_btree_inline_value_limit . st page_size ) {
                    = out + out 13
                } {
                    = out + out 5
                    = out + out vn
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ out
}

@ __page_btree_leaf_payload_fits PageBtree tree ( Vec PageBtreeEntry ) entries → b {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ <= ( __page_btree_leaf_payload_len_for_tree tree entries ) ( page_payload_capacity . st page_size )
}

@ __page_btree_leaf_payload_range_fits PageBtree tree ( Vec PageBtreeEntry ) entries i from i to → b {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ? | <= to from <= from -1 {
        ^ F
    } {}
    ^ <= ( __page_btree_leaf_payload_range_len_for_tree tree entries from to ) ( page_payload_capacity . st page_size )
}

@ __page_btree_internal_payload_len ( Vec PageBtreeChild ) children → i {
    ^ ( __page_btree_internal_payload_range_len children 0 ( vec_len [PageBtreeChild] children ) )
}

@ __page_btree_internal_payload_range_len ( Vec PageBtreeChild ) children i from i to → i {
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

@ __page_btree_internal_payload_fits ( Vec PageBtreeChild ) children i page_size → b {
    ^ <= ( __page_btree_internal_payload_len children ) ( page_payload_capacity page_size )
}

@ __page_btree_internal_payload_range_fits ( Vec PageBtreeChild ) children i from i to i page_size → b {
    ? | <= to from <= from -1 {
        ^ F
    } {}
    ^ <= ( __page_btree_internal_payload_range_len children from to ) ( page_payload_capacity page_size )
}

@ __page_btree_decode_leaf_into ( Vec u ) payload ( Vec PageBtreeEntry ) out → !v NurlDbErr {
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

@ __page_btree_decode_leaf_for_tree_into PageBtree tree ( Vec u ) payload ( Vec PageBtreeEntry ) out → !v NurlDbErr {
    ? ! ( __page_btree_leaf_magic_ok payload ) {
        ^ ( __page_btree_decode_leaf_into payload out )
    } {}
    : ?u32 count_opt ( bytes_read_u32_be payload 4 )
    : ~ i count 0
    ?? count_opt { T x → = count # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ~ i off 8
    : ~ i k 0
    ~ < k count {
        : ?u32 kn_opt ( bytes_read_u32_be payload off )
        : ~ i kn 0
        ?? kn_opt { T x → = kn # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        = off + off 4
        ? > + off kn ( vec_len [u] payload ) { ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } } } {}
        : ( Vec u ) key ( bytes_slice payload off + off kn )
        = off + off kn
        : ?u tag_opt ( vec_get [u] payload off )
        : ~ i tag 0
        ?? tag_opt {
            T t → = tag # i t
            F _ → {
                ( vec_free [u] key )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
        = off + off 1
        ? == tag 0 {
            : ?u32 vn_opt ( bytes_read_u32_be payload off )
            : ~ i vn 0
            ?? vn_opt {
                T x → = vn # i x
                F _ → {
                    ( vec_free [u] key )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                }
            }
            = off + off 4
            ? > + off vn ( vec_len [u] payload ) {
                ( vec_free [u] key )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
            } {}
            : ( Vec u ) value ( bytes_slice payload off + off vn )
            = off + off vn
            ( vec_push [PageBtreeEntry] out @ PageBtreeEntry { key value } )
        } {
            ? != tag 1 {
                ( vec_free [u] key )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            : ?u32 total_opt ( bytes_read_u32_be payload off )
            : ?u64 first_opt ( bytes_read_u64_be payload + off 4 )
            : ~ i total_len 0
            : ~ i first_page_id 0
            ?? total_opt {
                T x → = total_len # i x
                F _ → {
                    ( vec_free [u] key )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                }
            }
            ?? first_opt {
                T x → = first_page_id # i x
                F _ → {
                    ( vec_free [u] key )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                }
            }
            = off + off 12
            : !( Vec u ) NurlDbErr value_r ( __page_btree_load_overflow_value tree first_page_id total_len )
            ?? value_r {
                F e → {
                    ( vec_free [u] key )
                    ^ @ !v NurlDbErr { F e }
                }
                T value → ( vec_push [PageBtreeEntry] out @ PageBtreeEntry { key value } )
            }
        }
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_btree_leaf_first_key_from_payload ( Vec u ) payload → !( Vec u ) NurlDbErr {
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

@ __page_btree_encode_internal_range ( Vec PageBtreeChild ) children i from i to i page_size → !( Vec u ) NurlDbErr {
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

@ __page_btree_decode_internal ( Vec u ) payload → !( Vec PageBtreeChild ) NurlDbErr {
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

pub @ page_btree_new_with_allocator i page_size PageAllocator allocator → !PageBtree NurlDbErr {
    : PageCache cache ( page_cache_new )
    : ( Vec PageBtreeEntry ) empty_entries ( vec_new [PageBtreeEntry] )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf empty_entries 0 0 page_size )
    ( vec_free [PageBtreeEntry] empty_entries )
    ?? payload_r {
        F e → {
            ( page_cache_free cache )
            ^ @ !PageBtree NurlDbErr { F e }
        }
        T payload → {
            : i root_id ( page_alloc_take allocator )
            : Page root @ Page { root_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty cache root )
            ( vec_free [u] payload )
            ?? put_r {
                F e → {
                    ( page_cache_free cache )
                    ^ @ !PageBtree NurlDbErr { F e }
                }
                T _ → {
                    : *PageBtreeState st # *PageBtreeState ( nurl_alloc Z PageBtreeState )
                    = . st cache cache
                    = . st allocator allocator
                    = . st owns_allocator F
                    = . st root_page_id root_id
                    = . st next_page_id ( page_alloc_next_id allocator )
                    = . st page_size page_size
                    ^ @ !PageBtree NurlDbErr { T @ PageBtree { # s st } }
                }
            }
        }
    }
}

pub @ page_btree_new_loaded_with_allocator i page_size PageAllocator allocator → !PageBtree NurlDbErr {
    : *PageBtreeState st # *PageBtreeState ( nurl_alloc Z PageBtreeState )
    = . st cache ( page_cache_new )
    = . st allocator allocator
    = . st owns_allocator F
    = . st root_page_id 0
    = . st next_page_id ( page_alloc_next_id allocator )
    = . st page_size page_size
    ^ @ !PageBtree NurlDbErr { T @ PageBtree { # s st } }
}

pub @ page_btree_new i page_size → !PageBtree NurlDbErr {
    : PageAllocator allocator ( page_alloc_new 0 )
    : !PageBtree NurlDbErr tree_r ( page_btree_new_with_allocator page_size allocator )
    ?? tree_r {
        F e → {
            ( page_alloc_free allocator )
            ^ @ !PageBtree NurlDbErr { F e }
        }
        T tree → {
            : *PageBtreeState st # *PageBtreeState . tree ctl
            = . st owns_allocator T
            ^ @ !PageBtree NurlDbErr { T tree }
        }
    }
}

pub @ page_btree_free PageBtree tree → v {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ( page_cache_free . st cache )
    ? . st owns_allocator {
        ( page_alloc_free . st allocator )
    } {}
    ( nurl_free . tree ctl )
}

pub @ page_btree_cache PageBtree tree → PageCache {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ . st cache
}

pub @ page_btree_root_kind PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr root_r ( page_cache_get_clone . st cache . st root_page_id )
    ?? root_r {
        T page → {
            : i kind . page kind
            ( page_free page )
            ^ kind
        }
        F _ → {}
    }
    ^ 0
}

pub @ page_btree_page_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_cache_len . st cache )
}

pub @ page_btree_reachable_page_count PageBtree tree → i {
    : ( Vec i ) ids ( vec_new [i] )
    : !v NurlDbErr got ( page_btree_collect_page_ids tree ids )
    ?? got { F _ → {} T _ → {} }
    : i n ( vec_len [i] ids )
    ( vec_free [i] ids )
    ^ n
}

pub @ page_btree_root_page_id PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ . st root_page_id
}

pub @ page_btree_next_page_id PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_alloc_next_id . st allocator )
}

pub @ page_btree_free_page_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_alloc_free_count . st allocator )
}

pub @ page_btree_retired_page_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_alloc_retired_count . st allocator )
}

pub @ page_btree_overflow_page_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ~ i out 0
    : ~ i page_id 0
    ~ < page_id ( page_alloc_next_id . st allocator ) {
        : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
        ?? page_r {
            T page → {
                ? == . page kind ( page_kind_overflow ) { = out + out 1 } {}
                ( page_free page )
            }
            F _ → {}
        }
        = page_id + page_id 1
    }
    ^ out
}

@ __page_btree_take_page_id PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : i page_id ( page_alloc_take . st allocator )
    = . st next_page_id ( page_alloc_next_id . st allocator )
    ^ page_id
}

@ __page_btree_retire_page_ids PageBtree tree ( Vec i ) page_ids → v {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ~ i k 0
    ~ < k ( vec_len [i] page_ids ) {
        : ?i got ( vec_get [i] page_ids k )
        ?? got {
            T page_id → ( page_alloc_retire . st allocator page_id )
            F _ → {}
        }
        = k + k 1
    }
}

@ __page_btree_retire_subtree_ids PageBtree tree i page_id → !v NurlDbErr {
    : ( Vec i ) ids ( vec_new [i] )
    : !v NurlDbErr collect_r ( __page_btree_verify_page_ids tree page_id ids )
    ?? collect_r {
        F e → {
            ( vec_free [i] ids )
            ^ @ !v NurlDbErr { F e }
        }
        T _ → {}
    }
    ( __page_btree_retire_page_ids tree ids )
    ( vec_free [i] ids )
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_btree_retire_one_page PageBtree tree i page_id → v {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ( page_alloc_retire . st allocator page_id )
}

pub @ page_btree_flush_dirty PageBtree tree PageFile pf → !i NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_cache_flush_dirty . st cache pf )
}

pub @ page_btree_load_from_page_file PageBtree tree PageFile pf i root_page_id i next_page_id i checkpoint_lsn → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ( page_cache_free . st cache )
    = . st cache ( page_cache_new )
    ? . st owns_allocator {
        ( page_alloc_reset . st allocator next_page_id )
    } {
        ( page_alloc_ensure_next . st allocator next_page_id )
    }
    = . st root_page_id root_page_id
    = . st next_page_id next_page_id
    ^ ( __page_btree_load_page_from_file tree pf root_page_id checkpoint_lsn )
}

@ __page_btree_load_page_from_file PageBtree tree PageFile pf i page_id i checkpoint_lsn → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr root_r ( page_file_read_page pf page_id )
    ?? root_r {
        F e → ^ @ !v NurlDbErr { F e }
        T root → {
            ? > . root lsn checkpoint_lsn {
                ( page_free root )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            : !v NurlDbErr ins_root ( page_cache_insert_clean . st cache root )
            ?? ins_root {
                F e → {
                    ( page_free root )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {}
            }
            ? == . root kind ( page_kind_leaf ) {
                : !v NurlDbErr overflow_r ( __page_btree_load_leaf_overflow_from_file tree pf . root payload checkpoint_lsn )
                ( page_free root )
                ^ overflow_r
            } {}
            ? != . root kind ( page_kind_internal ) {
                ( page_free root )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . root payload )
            ( page_free root )
            ?? children_r {
                F e → ^ @ !v NurlDbErr { F e }
                T children → {
                    : i n ( vec_len [PageBtreeChild] children )
                    : ~ i k 0
                    ~ < k n {
                        : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children k )
                        ?? child_opt {
                            T child → {
                                : !v NurlDbErr loaded ( __page_btree_load_page_from_file tree pf . child page_id checkpoint_lsn )
                                ?? loaded {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ __page_btree_collect_page_into PageBtree tree i page_id ( Vec PageBtreeEntry ) out → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr root_r ( page_cache_get_clone . st cache page_id )
    ?? root_r {
        F e → ^ @ !v NurlDbErr { F e }
        T root → {
            ? == . root kind ( page_kind_leaf ) {
                : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . root payload out )
                ( page_free root )
                ^ dec
            } {}
            ? != . root kind ( page_kind_internal ) {
                ( page_free root )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . root payload )
            ( page_free root )
            ?? children_r {
                F e → ^ @ !v NurlDbErr { F e }
                T children → {
                    : i n ( vec_len [PageBtreeChild] children )
                    : ~ i k 0
                    ~ < k n {
                        : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children k )
                        ?? child_opt {
                            T child → {
                                : !v NurlDbErr dec ( __page_btree_collect_page_into tree . child page_id out )
                                ?? dec {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ __page_btree_collect_into PageBtree tree ( Vec PageBtreeEntry ) out → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( __page_btree_collect_page_into tree . st root_page_id out )
}

@ __page_btree_leaf_entry_count ( Vec u ) payload → !i NurlDbErr {
    : i off ? ( __page_btree_leaf_magic_ok payload ) 4 0
    : ?u32 count_opt ( bytes_read_u32_be payload off )
    ?? count_opt {
        T count → ^ @ !i NurlDbErr { T # i count }
        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

@ __page_btree_count_page PageBtree tree i page_id → !i NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !i NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !i NurlDbErr count_r ( __page_btree_leaf_entry_count . page payload )
                ( page_free page )
                ^ count_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !i NurlDbErr { F e }
                T children → {
                    : ~ i total 0
                    : ~ i k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
                        ?? got {
                            T child → {
                                : !i NurlDbErr count_r ( __page_btree_count_page tree . child page_id )
                                ?? count_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !i NurlDbErr { F e }
                                    }
                                    T n → = total + total n
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !i NurlDbErr { T total }
                }
            }
        }
    }
}

@ __page_btree_get_leaf PageBtree tree Page page ( Vec u ) key → ?( Vec u ) {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
    ( page_free page )
    ?? dec {
        F _ → {
            ( __page_btree_entries_free entries )
            ^ @ ?( Vec u ) { F ( vec_new [u] ) }
        }
        T _ → {}
    }
    : i idx ( __page_btree_lower_bound entries key )
    ? < idx ( vec_len [PageBtreeEntry] entries ) {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries idx )
        ?? got {
            T e → {
                ? == ( __page_bytes_cmp . e key key ) 0 {
                    : ( Vec u ) out ( __page_bytes_clone . e value )
                    ( __page_btree_entries_free entries )
                    ^ @ ?( Vec u ) { T out }
                } {}
            }
            F _ → {}
        }
    } {}
    ( __page_btree_entries_free entries )
    ^ @ ?( Vec u ) { F ( vec_new [u] ) }
}

@ __page_btree_get_from_page PageBtree tree i page_id ( Vec u ) key → ?( Vec u ) {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                ^ ( __page_btree_get_leaf tree page key )
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ ?( Vec u ) { F ( vec_new [u] ) }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
                T children → {
                    : i idx ( __page_btree_child_index_for_key children key )
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children idx )
                    ?? child_opt {
                        T child → {
                            : ?( Vec u ) found ( __page_btree_get_from_page tree . child page_id key )
                            ( __page_btree_children_free children )
                            ^ found
                        }
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ ?( Vec u ) { F ( vec_new [u] ) }
                        }
                    }
                }
            }
        }
    }
}

pub @ page_btree_entries_snapshot PageBtree tree → !( Vec PageBtreeEntry ) NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr got ( __page_btree_collect_into tree entries )
    ?? got {
        T _ → ^ @ !( Vec PageBtreeEntry ) NurlDbErr { T entries }
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !( Vec PageBtreeEntry ) NurlDbErr { F e }
        }
    }
}

@ __page_btree_rebuild PageBtree tree ( Vec PageBtreeEntry ) entries → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec i ) old_pages ( vec_new [i] )
    : !v NurlDbErr old_ids ( page_btree_collect_page_ids tree old_pages )
    ?? old_ids {
        F e → {
            ( vec_free [i] old_pages )
            ^ @ !v NurlDbErr { F e }
        }
        T _ → {}
    }
    ( page_cache_free . st cache )
    = . st cache ( page_cache_new )
    : i count ( vec_len [PageBtreeEntry] entries )
    ? <= count 2 {
        : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries 0 count )
        ?? payload_r {
            F e → {
                ( vec_free [i] old_pages )
                ^ @ !v NurlDbErr { F e }
            }
            T payload → {
                : i new_root_id ( __page_btree_take_page_id tree )
                : Page root @ Page { new_root_id ( page_kind_leaf ) 0 payload }
                : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache root )
                ( vec_free [u] payload )
                ?? put_r {
                    T _ → {}
                    F e → {
                        ( vec_free [i] old_pages )
                        ^ @ !v NurlDbErr { F e }
                    }
                }
                = . st root_page_id new_root_id
                ( __page_btree_retire_page_ids tree old_pages )
                ( vec_free [i] old_pages )
                ^ @ !v NurlDbErr { T 0 }
            }
        }
    } {}

    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : ~ i from 0
    ~ < from count {
        : i to + from 2
        ? > to count { = to count } {}
        : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries from to )
        ?? payload_r {
            F e → {
                ( __page_btree_children_free children )
                ( vec_free [i] old_pages )
                ^ @ !v NurlDbErr { F e }
            }
            T payload → {
                : i page_id ( __page_btree_take_page_id tree )
                : Page leaf @ Page { page_id ( page_kind_leaf ) 0 payload }
                : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache leaf )
                ( vec_free [u] payload )
                ?? put_r {
                    F e → {
                        ( __page_btree_children_free children )
                        ( vec_free [i] old_pages )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : ?PageBtreeEntry first_opt ( vec_get [PageBtreeEntry] entries from )
                ?? first_opt {
                    T first → ( vec_push [PageBtreeChild] children @ PageBtreeChild { page_id ( __page_bytes_clone . first key ) } )
                    F _ → {}
                }
            }
        }
        = from to
    }

    ~ > ( vec_len [PageBtreeChild] children ) 2 {
        : ( Vec PageBtreeChild ) parents ( vec_new [PageBtreeChild] )
        : ~ i child_from 0
        : i child_count ( vec_len [PageBtreeChild] children )
        ~ < child_from child_count {
            : i child_to + child_from 2
            ? > child_to child_count { = child_to child_count } {}
            : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal_range children child_from child_to . st page_size )
            ?? payload_r {
                F e → {
                    ( __page_btree_children_free parents )
                    ( __page_btree_children_free children )
                    ( vec_free [i] old_pages )
                    ^ @ !v NurlDbErr { F e }
                }
                T payload → {
                    : i page_id ( __page_btree_take_page_id tree )
                    : Page internal @ Page { page_id ( page_kind_internal ) 0 payload }
                    : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache internal )
                    ( vec_free [u] payload )
                    ?? put_r {
                        F e → {
                            ( __page_btree_children_free parents )
                            ( __page_btree_children_free children )
                            ( vec_free [i] old_pages )
                            ^ @ !v NurlDbErr { F e }
                        }
                        T _ → {}
                    }
                    : ?PageBtreeChild first_child ( vec_get [PageBtreeChild] children child_from )
                    ?? first_child {
                        T child → ( vec_push [PageBtreeChild] parents @ PageBtreeChild { page_id ( __page_bytes_clone . child first_key ) } )
                        F _ → {}
                    }
                }
            }
            = child_from child_to
        }
        ( __page_btree_children_free children )
        = children parents
    }

    : !( Vec u ) NurlDbErr root_payload_r ( __page_btree_encode_internal children . st page_size )
    ?? root_payload_r {
        F e → {
            ( __page_btree_children_free children )
            ( vec_free [i] old_pages )
            ^ @ !v NurlDbErr { F e }
        }
        T root_payload → {
            : i new_root_id ( __page_btree_take_page_id tree )
            : Page root @ Page { new_root_id ( page_kind_internal ) 0 root_payload }
            : !v NurlDbErr put_root ( page_cache_insert_dirty . st cache root )
            ( vec_free [u] root_payload )
            ( __page_btree_children_free children )
            ?? put_root {
                T _ → {
                    = . st root_page_id new_root_id
                    ( __page_btree_retire_page_ids tree old_pages )
                    ( vec_free [i] old_pages )
                    ^ @ !v NurlDbErr { T 0 }
                }
                F e → {
                    ( vec_free [i] old_pages )
                    ^ @ !v NurlDbErr { F e }
                }
            }
        }
    }
}

@ __page_btree_child_index_for_key ( Vec PageBtreeChild ) children ( Vec u ) key → i {
    : i n ( vec_len [PageBtreeChild] children )
    ? <= n 1 { ^ 0 } {}
    : ~ i idx 0
    : ~ i k 1
    ~ < k n {
        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
        ?? got {
            T child → ? <= ( __page_bytes_cmp . child first_key key ) 0 { = idx k } {}
            F _ → {}
        }
        = k + k 1
    }
    ^ idx
}

@ __page_btree_make_leaf_child PageBtree tree ( Vec PageBtreeEntry ) entries i from i to → !PageBtreeChild NurlDbErr {
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries from to )
    ?? payload_r {
        F e → ^ @ !PageBtreeChild NurlDbErr { F e }
        T payload → {
            : i page_id ( __page_btree_take_page_id tree )
            : Page leaf @ Page { page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) leaf )
            ( vec_free [u] payload )
            ?? put_r {
                F e → ^ @ !PageBtreeChild NurlDbErr { F e }
                T _ → {}
            }
            : ?PageBtreeEntry first_opt ( vec_get [PageBtreeEntry] entries from )
            ?? first_opt {
                T first → ^ @ !PageBtreeChild NurlDbErr { T @ PageBtreeChild { page_id ( __page_bytes_clone . first key ) } }
                F _ → ^ @ !PageBtreeChild NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
    }
}

@ __page_btree_make_internal_child PageBtree tree ( Vec PageBtreeChild ) children i from i to → !PageBtreeChild NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ? <= to from {
        ^ @ !PageBtreeChild NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal_range children from to . st page_size )
    ?? payload_r {
        F e → ^ @ !PageBtreeChild NurlDbErr { F e }
        T payload → {
            : i page_id ( __page_btree_take_page_id tree )
            : Page internal @ Page { page_id ( page_kind_internal ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache internal )
            ( vec_free [u] payload )
            ?? put_r {
                F e → ^ @ !PageBtreeChild NurlDbErr { F e }
                T _ → {}
            }
            : ?PageBtreeChild first_opt ( vec_get [PageBtreeChild] children from )
            ?? first_opt {
                T first → ^ @ !PageBtreeChild NurlDbErr { T @ PageBtreeChild { page_id ( __page_bytes_clone . first first_key ) } }
                F _ → ^ @ !PageBtreeChild NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
    }
}

@ __page_btree_update_leaf_existing_cow PageBtree tree i page_id Page page ( Vec u ) key ( Vec u ) value → !PageBtreeCowResult NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
    ?? dec {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeCowResult NurlDbErr { F e }
        }
        T _ → {}
    }
    : i idx ( __page_btree_lower_bound entries key )
    : ~ b exists F
    ? < idx ( vec_len [PageBtreeEntry] entries ) {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries idx )
        ?? got {
            T entry → ? == ( __page_bytes_cmp . entry key key ) 0 { = exists T } {}
            F _ → {}
        }
    } {}
    ? ! exists {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
    } {}
    ( __page_btree_entries_put entries key value )
    ? ! ( __page_btree_leaf_payload_fits tree entries ) {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries 0 ( vec_len [PageBtreeEntry] entries ) )
    ?? payload_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeCowResult NurlDbErr { F e }
        }
        T payload → {
            : i new_page_id ( __page_btree_take_page_id tree )
            : Page new_page @ Page { new_page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) new_page )
            ( vec_free [u] payload )
            ?? put_r {
                F e → {
                    ( __page_btree_entries_free entries )
                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                }
                T _ → {}
            }
            : ?PageBtreeEntry first_opt ( vec_get [PageBtreeEntry] entries 0 )
            : ( Vec u ) first_key ( vec_new [u] )
            ?? first_opt {
                T first → {
                    ( vec_free [u] first_key )
                    = first_key ( __page_bytes_clone . first key )
                }
                F _ → {}
            }
            ( __page_btree_entries_free entries )
            : !v NurlDbErr retire_r ( __page_btree_retire_subtree_ids tree page_id )
            ?? retire_r {
                F e → {
                    ( vec_free [u] first_key )
                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                }
                T _ → {}
            }
            ^ @ !PageBtreeCowResult NurlDbErr { T @ PageBtreeCowResult { T new_page_id first_key } }
        }
    }
}

@ __page_btree_update_existing_cow_page PageBtree tree i page_id ( Vec u ) key ( Vec u ) value → !PageBtreeCowResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !PageBtreeCowResult NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !PageBtreeCowResult NurlDbErr leaf_r ( __page_btree_update_leaf_existing_cow tree page_id page key value )
                ( page_free page )
                ^ leaf_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !PageBtreeCowResult NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !PageBtreeCowResult NurlDbErr { F e }
                T children → {
                    : i idx ( __page_btree_child_index_for_key children key )
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children idx )
                    ?? child_opt {
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ !PageBtreeCowResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                        T child → {
                            : !PageBtreeCowResult NurlDbErr upd_r ( __page_btree_update_existing_cow_page tree . child page_id key value )
                            ?? upd_r {
                                F e → {
                                    ( __page_btree_children_free children )
                                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                }
                                T upd → {
                                    ? ! . upd found {
                                        ( __page_btree_cow_result_free upd )
                                        ( __page_btree_children_free children )
                                        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
                                    } {}
                                    : ?PageBtreeChild old_child ( vec_remove [PageBtreeChild] children idx )
                                    ?? old_child { T c → ( __page_btree_child_free c ) F _ → {} }
                                    : b _ ( vec_insert [PageBtreeChild] children idx @ PageBtreeChild { . upd page_id ( __page_bytes_clone . upd first_key ) } )
                                    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal children . st page_size )
                                    ?? payload_r {
                                        F e → {
                                            ( __page_btree_cow_result_free upd )
                                            ( __page_btree_children_free children )
                                            ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                        }
                                        T payload → {
                                            : i new_page_id ( __page_btree_take_page_id tree )
                                            : Page new_page @ Page { new_page_id ( page_kind_internal ) 0 payload }
                                            : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache new_page )
                                            ( vec_free [u] payload )
                                            ?? put_r {
                                                F e → {
                                                    ( __page_btree_cow_result_free upd )
                                                    ( __page_btree_children_free children )
                                                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                                }
                                                T _ → {}
                                            }
                                            : ?PageBtreeChild first_child ( vec_get [PageBtreeChild] children 0 )
                                            : ( Vec u ) first_key ( vec_new [u] )
                                            ?? first_child {
                                                T fc → {
                                                    ( vec_free [u] first_key )
                                                    = first_key ( __page_bytes_clone . fc first_key )
                                                }
                                                F _ → {}
                                            }
                                            ( __page_btree_retire_one_page tree page_id )
                                            ( __page_btree_cow_result_free upd )
                                            ( __page_btree_children_free children )
                                            ^ @ !PageBtreeCowResult NurlDbErr { T @ PageBtreeCowResult { T new_page_id first_key } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_put_existing_cow PageBtree tree ( Vec u ) key ( Vec u ) value → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !PageBtreeCowResult NurlDbErr upd_r ( __page_btree_update_existing_cow_page tree . st root_page_id key value )
    ?? upd_r {
        F e → ^ @ !b NurlDbErr { F e }
        T upd → {
            ? . upd found {
                = . st root_page_id . upd page_id
                ( __page_btree_cow_result_free upd )
                ^ @ !b NurlDbErr { T T }
            } {}
            ( __page_btree_cow_result_free upd )
            ^ @ !b NurlDbErr { T F }
        }
    }
}

@ __page_btree_insert_leaf_no_split_cow PageBtree tree i page_id Page page ( Vec u ) key ( Vec u ) value → !PageBtreeCowResult NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
    ?? dec {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeCowResult NurlDbErr { F e }
        }
        T _ → {}
    }
    : i idx ( __page_btree_lower_bound entries key )
    : ~ b exists F
    ? < idx ( vec_len [PageBtreeEntry] entries ) {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries idx )
        ?? got {
            T entry → ? == ( __page_bytes_cmp . entry key key ) 0 { = exists T } {}
            F _ → {}
        }
    } {}
    ? exists {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
    } {}
    ( __page_btree_entries_put entries key value )
    ? ! ( __page_btree_leaf_payload_fits tree entries ) {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries 0 ( vec_len [PageBtreeEntry] entries ) )
    ?? payload_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeCowResult NurlDbErr { F e }
        }
        T payload → {
            : i new_page_id ( __page_btree_take_page_id tree )
            : Page new_page @ Page { new_page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) new_page )
            ( vec_free [u] payload )
            ?? put_r {
                F e → {
                    ( __page_btree_entries_free entries )
                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                }
                T _ → {}
            }
            : ?PageBtreeEntry first_opt ( vec_get [PageBtreeEntry] entries 0 )
            : ( Vec u ) first_key ( vec_new [u] )
            ?? first_opt {
                T first → {
                    ( vec_free [u] first_key )
                    = first_key ( __page_bytes_clone . first key )
                }
                F _ → {}
            }
            ( __page_btree_entries_free entries )
            : !v NurlDbErr retire_r ( __page_btree_retire_subtree_ids tree page_id )
            ?? retire_r {
                F e → {
                    ( vec_free [u] first_key )
                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                }
                T _ → {}
            }
            ^ @ !PageBtreeCowResult NurlDbErr { T @ PageBtreeCowResult { T new_page_id first_key } }
        }
    }
}

@ __page_btree_insert_no_split_cow_page PageBtree tree i page_id ( Vec u ) key ( Vec u ) value → !PageBtreeCowResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !PageBtreeCowResult NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !PageBtreeCowResult NurlDbErr leaf_r ( __page_btree_insert_leaf_no_split_cow tree page_id page key value )
                ( page_free page )
                ^ leaf_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !PageBtreeCowResult NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !PageBtreeCowResult NurlDbErr { F e }
                T children → {
                    : i idx ( __page_btree_child_index_for_key children key )
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children idx )
                    ?? child_opt {
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ !PageBtreeCowResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                        T child → {
                            : !PageBtreeCowResult NurlDbErr ins_r ( __page_btree_insert_no_split_cow_page tree . child page_id key value )
                            ?? ins_r {
                                F e → {
                                    ( __page_btree_children_free children )
                                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                }
                                T ins → {
                                    ? ! . ins found {
                                        ( __page_btree_cow_result_free ins )
                                        ( __page_btree_children_free children )
                                        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
                                    } {}
                                    : ?PageBtreeChild old_child ( vec_remove [PageBtreeChild] children idx )
                                    ?? old_child { T c → ( __page_btree_child_free c ) F _ → {} }
                                    : b _ ( vec_insert [PageBtreeChild] children idx @ PageBtreeChild { . ins page_id ( __page_bytes_clone . ins first_key ) } )
                                    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal children . st page_size )
                                    ?? payload_r {
                                        F e → {
                                            ( __page_btree_cow_result_free ins )
                                            ( __page_btree_children_free children )
                                            ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                        }
                                        T payload → {
                                            : i new_page_id ( __page_btree_take_page_id tree )
                                            : Page new_page @ Page { new_page_id ( page_kind_internal ) 0 payload }
                                            : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache new_page )
                                            ( vec_free [u] payload )
                                            ?? put_r {
                                                F e → {
                                                    ( __page_btree_cow_result_free ins )
                                                    ( __page_btree_children_free children )
                                                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                                }
                                                T _ → {}
                                            }
                                            : ?PageBtreeChild first_child ( vec_get [PageBtreeChild] children 0 )
                                            : ( Vec u ) first_key ( vec_new [u] )
                                            ?? first_child {
                                                T fc → {
                                                    ( vec_free [u] first_key )
                                                    = first_key ( __page_bytes_clone . fc first_key )
                                                }
                                                F _ → {}
                                            }
                                            ( __page_btree_retire_one_page tree page_id )
                                            ( __page_btree_cow_result_free ins )
                                            ( __page_btree_children_free children )
                                            ^ @ !PageBtreeCowResult NurlDbErr { T @ PageBtreeCowResult { T new_page_id first_key } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_put_insert_no_split_cow PageBtree tree ( Vec u ) key ( Vec u ) value → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !PageBtreeCowResult NurlDbErr ins_r ( __page_btree_insert_no_split_cow_page tree . st root_page_id key value )
    ?? ins_r {
        F e → ^ @ !b NurlDbErr { F e }
        T ins → {
            ? . ins found {
                = . st root_page_id . ins page_id
                ( __page_btree_cow_result_free ins )
                ^ @ !b NurlDbErr { T T }
            } {}
            ( __page_btree_cow_result_free ins )
            ^ @ !b NurlDbErr { T F }
        }
    }
}

@ __page_btree_insert_split_leaf PageBtree tree i page_id Page page ( Vec u ) key ( Vec u ) value → !PageBtreeInsertResult NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
    ?? dec {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeInsertResult NurlDbErr { F e }
        }
        T _ → {}
    }
    : i idx ( __page_btree_lower_bound entries key )
    : ~ b exists F
    ? < idx ( vec_len [PageBtreeEntry] entries ) {
        : ?PageBtreeEntry got ( vec_get [PageBtreeEntry] entries idx )
        ?? got {
            T entry → ? == ( __page_bytes_cmp . entry key key ) 0 { = exists T } {}
            F _ → {}
        }
    } {}
    ? exists {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeInsertResult NurlDbErr { T ( __page_btree_insert_result_none ) }
    } {}
    ( __page_btree_entries_put entries key value )
    ? ( __page_btree_leaf_payload_fits tree entries ) {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeInsertResult NurlDbErr { T ( __page_btree_insert_result_none ) }
    } {}
    : i count ( vec_len [PageBtreeEntry] entries )
    : i mid / + count 1 2
    : !PageBtreeChild NurlDbErr left_r ( __page_btree_make_leaf_child tree entries 0 mid )
    ?? left_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeInsertResult NurlDbErr { F e }
        }
        T left → {
            : !PageBtreeChild NurlDbErr right_r ( __page_btree_make_leaf_child tree entries mid count )
            ( __page_btree_entries_free entries )
            ?? right_r {
                F e → {
                    ( __page_btree_child_free left )
                    ^ @ !PageBtreeInsertResult NurlDbErr { F e }
                }
                T right → {
                    : ( Vec PageBtreeChild ) out ( vec_new [PageBtreeChild] )
                    ( vec_push [PageBtreeChild] out left )
                    ( vec_push [PageBtreeChild] out right )
                    : !v NurlDbErr retire_r ( __page_btree_retire_subtree_ids tree page_id )
                    ?? retire_r {
                        F e → {
                            ( __page_btree_children_free out )
                            ^ @ !PageBtreeInsertResult NurlDbErr { F e }
                        }
                        T _ → ^ @ !PageBtreeInsertResult NurlDbErr { T @ PageBtreeInsertResult { T out } }
                    }
                }
            }
        }
    }
}

@ __page_btree_internal_children_with_insert PageBtree tree ( Vec PageBtreeChild ) children i idx PageBtreeInsertResult ins → !( Vec PageBtreeChild ) NurlDbErr {
    : ( Vec PageBtreeChild ) next ( vec_new [PageBtreeChild] )
    : i n ( vec_len [PageBtreeChild] children )
    : ~ i k 0
    ~ < k n {
        ? == k idx {
            : ~ i j 0
            ~ < j ( vec_len [PageBtreeChild] . ins children ) {
                : ?PageBtreeChild got_new ( vec_get [PageBtreeChild] . ins children j )
                ?? got_new {
                    T child → ( vec_push [PageBtreeChild] next @ PageBtreeChild { . child page_id ( __page_bytes_clone . child first_key ) } )
                    F _ → {}
                }
                = j + j 1
            }
        } {
            : ?PageBtreeChild got_old ( vec_get [PageBtreeChild] children k )
            ?? got_old {
                T child → ( vec_push [PageBtreeChild] next @ PageBtreeChild { . child page_id ( __page_bytes_clone . child first_key ) } )
                F _ → {}
            }
        }
        = k + k 1
    }
    ? == n 0 {
        ( __page_btree_children_free next )
        ^ @ !( Vec PageBtreeChild ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    ^ @ !( Vec PageBtreeChild ) NurlDbErr { T next }
}

@ __page_btree_internal_result_from_children PageBtree tree i page_id ( Vec PageBtreeChild ) children → !PageBtreeInsertResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ? ( __page_btree_internal_payload_fits children . st page_size ) {
        : !PageBtreeChild NurlDbErr child_r ( __page_btree_make_internal_child tree children 0 ( vec_len [PageBtreeChild] children ) )
        ?? child_r {
            F e → ^ @ !PageBtreeInsertResult NurlDbErr { F e }
            T child → {
                : ( Vec PageBtreeChild ) out ( vec_new [PageBtreeChild] )
                ( vec_push [PageBtreeChild] out child )
                ( __page_btree_retire_one_page tree page_id )
                ^ @ !PageBtreeInsertResult NurlDbErr { T @ PageBtreeInsertResult { T out } }
            }
        }
    } {}
    : i count ( vec_len [PageBtreeChild] children )
    : i mid / + count 1 2
    : !PageBtreeChild NurlDbErr left_r ( __page_btree_make_internal_child tree children 0 mid )
    ?? left_r {
        F e → ^ @ !PageBtreeInsertResult NurlDbErr { F e }
        T left → {
            : !PageBtreeChild NurlDbErr right_r ( __page_btree_make_internal_child tree children mid count )
            ?? right_r {
                F e → {
                    ( __page_btree_child_free left )
                    ^ @ !PageBtreeInsertResult NurlDbErr { F e }
                }
                T right → {
                    : ( Vec PageBtreeChild ) out ( vec_new [PageBtreeChild] )
                    ( vec_push [PageBtreeChild] out left )
                    ( vec_push [PageBtreeChild] out right )
                    ( __page_btree_retire_one_page tree page_id )
                    ^ @ !PageBtreeInsertResult NurlDbErr { T @ PageBtreeInsertResult { T out } }
                }
            }
        }
    }
}

@ __page_btree_insert_split_page PageBtree tree i page_id ( Vec u ) key ( Vec u ) value → !PageBtreeInsertResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !PageBtreeInsertResult NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !PageBtreeInsertResult NurlDbErr leaf_r ( __page_btree_insert_split_leaf tree page_id page key value )
                ( page_free page )
                ^ leaf_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !PageBtreeInsertResult NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !PageBtreeInsertResult NurlDbErr { F e }
                T children → {
                    : i idx ( __page_btree_child_index_for_key children key )
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children idx )
                    ?? child_opt {
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ !PageBtreeInsertResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                        T child → {
                            : !PageBtreeInsertResult NurlDbErr ins_r ( __page_btree_insert_split_page tree . child page_id key value )
                            ?? ins_r {
                                F e → {
                                    ( __page_btree_children_free children )
                                    ^ @ !PageBtreeInsertResult NurlDbErr { F e }
                                }
                                T ins → {
                                    ? ! . ins applied {
                                        ( __page_btree_insert_result_free ins )
                                        ( __page_btree_children_free children )
                                        ^ @ !PageBtreeInsertResult NurlDbErr { T ( __page_btree_insert_result_none ) }
                                    } {}
                                    : !( Vec PageBtreeChild ) NurlDbErr next_r ( __page_btree_internal_children_with_insert tree children idx ins )
                                    ( __page_btree_insert_result_free ins )
                                    ( __page_btree_children_free children )
                                    ?? next_r {
                                        F e → ^ @ !PageBtreeInsertResult NurlDbErr { F e }
                                        T next_children → {
                                            : !PageBtreeInsertResult NurlDbErr out_r ( __page_btree_internal_result_from_children tree page_id next_children )
                                            ( __page_btree_children_free next_children )
                                            ^ out_r
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_put_insert_split_cow PageBtree tree ( Vec u ) key ( Vec u ) value → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !PageBtreeInsertResult NurlDbErr ins_r ( __page_btree_insert_split_page tree . st root_page_id key value )
    ?? ins_r {
        F e → ^ @ !b NurlDbErr { F e }
        T ins → {
            ? ! . ins applied {
                ( __page_btree_insert_result_free ins )
                ^ @ !b NurlDbErr { T F }
            } {}
            : i child_count ( vec_len [PageBtreeChild] . ins children )
            ? == child_count 1 {
                : ?PageBtreeChild got ( vec_get [PageBtreeChild] . ins children 0 )
                ?? got {
                    T child → {
                        = . st root_page_id . child page_id
                        ( __page_btree_insert_result_free ins )
                        ^ @ !b NurlDbErr { T T }
                    }
                    F _ → {
                        ( __page_btree_insert_result_free ins )
                        ^ @ !b NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    }
                }
            } {}
            : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal . ins children . st page_size )
            ?? payload_r {
                F e → {
                    ( __page_btree_insert_result_free ins )
                    ^ @ !b NurlDbErr { F e }
                }
                T payload → {
                    : i new_root_id ( __page_btree_take_page_id tree )
                    : Page root @ Page { new_root_id ( page_kind_internal ) 0 payload }
                    : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache root )
                    ( vec_free [u] payload )
                    ( __page_btree_insert_result_free ins )
                    ?? put_r {
                        F e → ^ @ !b NurlDbErr { F e }
                        T _ → {
                            = . st root_page_id new_root_id
                            ^ @ !b NurlDbErr { T T }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_delete_leaf_nonempty_cow PageBtree tree i page_id Page page ( Vec u ) key → !PageBtreeCowResult NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
    ?? dec {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeCowResult NurlDbErr { F e }
        }
        T _ → {}
    }
    : b removed ( __page_btree_entries_delete entries key )
    ? ! removed {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
    } {}
    ? <= ( vec_len [PageBtreeEntry] entries ) 0 {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries 0 ( vec_len [PageBtreeEntry] entries ) )
    ?? payload_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeCowResult NurlDbErr { F e }
        }
        T payload → {
            : i new_page_id ( __page_btree_take_page_id tree )
            : Page new_page @ Page { new_page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) new_page )
            ( vec_free [u] payload )
            ?? put_r {
                F e → {
                    ( __page_btree_entries_free entries )
                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                }
                T _ → {}
            }
            : ?PageBtreeEntry first_opt ( vec_get [PageBtreeEntry] entries 0 )
            : ( Vec u ) first_key ( vec_new [u] )
            ?? first_opt {
                T first → {
                    ( vec_free [u] first_key )
                    = first_key ( __page_bytes_clone . first key )
                }
                F _ → {}
            }
            ( __page_btree_entries_free entries )
            : !v NurlDbErr retire_r ( __page_btree_retire_subtree_ids tree page_id )
            ?? retire_r {
                F e → {
                    ( vec_free [u] first_key )
                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                }
                T _ → {}
            }
            ^ @ !PageBtreeCowResult NurlDbErr { T @ PageBtreeCowResult { T new_page_id first_key } }
        }
    }
}

@ __page_btree_delete_nonempty_cow_page PageBtree tree i page_id ( Vec u ) key → !PageBtreeCowResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !PageBtreeCowResult NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !PageBtreeCowResult NurlDbErr leaf_r ( __page_btree_delete_leaf_nonempty_cow tree page_id page key )
                ( page_free page )
                ^ leaf_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !PageBtreeCowResult NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !PageBtreeCowResult NurlDbErr { F e }
                T children → {
                    : i idx ( __page_btree_child_index_for_key children key )
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children idx )
                    ?? child_opt {
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ !PageBtreeCowResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                        T child → {
                            : !PageBtreeCowResult NurlDbErr del_r ( __page_btree_delete_nonempty_cow_page tree . child page_id key )
                            ?? del_r {
                                F e → {
                                    ( __page_btree_children_free children )
                                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                }
                                T del → {
                                    ? ! . del found {
                                        ( __page_btree_cow_result_free del )
                                        ( __page_btree_children_free children )
                                        ^ @ !PageBtreeCowResult NurlDbErr { T ( __page_btree_cow_not_found ) }
                                    } {}
                                    : ?PageBtreeChild old_child ( vec_remove [PageBtreeChild] children idx )
                                    ?? old_child { T c → ( __page_btree_child_free c ) F _ → {} }
                                    : b _ ( vec_insert [PageBtreeChild] children idx @ PageBtreeChild { . del page_id ( __page_bytes_clone . del first_key ) } )
                                    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal children . st page_size )
                                    ?? payload_r {
                                        F e → {
                                            ( __page_btree_cow_result_free del )
                                            ( __page_btree_children_free children )
                                            ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                        }
                                        T payload → {
                                            : i new_page_id ( __page_btree_take_page_id tree )
                                            : Page new_page @ Page { new_page_id ( page_kind_internal ) 0 payload }
                                            : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache new_page )
                                            ( vec_free [u] payload )
                                            ?? put_r {
                                                F e → {
                                                    ( __page_btree_cow_result_free del )
                                                    ( __page_btree_children_free children )
                                                    ^ @ !PageBtreeCowResult NurlDbErr { F e }
                                                }
                                                T _ → {}
                                            }
                                            : ?PageBtreeChild first_child ( vec_get [PageBtreeChild] children 0 )
                                            : ( Vec u ) first_key ( vec_new [u] )
                                            ?? first_child {
                                                T fc → {
                                                    ( vec_free [u] first_key )
                                                    = first_key ( __page_bytes_clone . fc first_key )
                                                }
                                                F _ → {}
                                            }
                                            ( __page_btree_retire_one_page tree page_id )
                                            ( __page_btree_cow_result_free del )
                                            ( __page_btree_children_free children )
                                            ^ @ !PageBtreeCowResult NurlDbErr { T @ PageBtreeCowResult { T new_page_id first_key } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_delete_nonempty_cow PageBtree tree ( Vec u ) key → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !PageBtreeCowResult NurlDbErr del_r ( __page_btree_delete_nonempty_cow_page tree . st root_page_id key )
    ?? del_r {
        F e → ^ @ !b NurlDbErr { F e }
        T del → {
            ? . del found {
                = . st root_page_id . del page_id
                ( __page_btree_cow_result_free del )
                ^ @ !b NurlDbErr { T T }
            } {}
            ( __page_btree_cow_result_free del )
            ^ @ !b NurlDbErr { T F }
        }
    }
}

@ __page_btree_reset_empty_root PageBtree tree → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries 0 0 )
    ( vec_free [PageBtreeEntry] entries )
    ?? payload_r {
        F e → ^ @ !v NurlDbErr { F e }
        T payload → {
            : i new_empty_root_id ( __page_btree_take_page_id tree )
            : Page root @ Page { new_empty_root_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache root )
            ( vec_free [u] payload )
            ?? put_r {
                F e → ^ @ !v NurlDbErr { F e }
                T _ → {
                    = . st root_page_id new_empty_root_id
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ __page_btree_page_kind_for_id PageBtree tree i page_id → !i NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !i NurlDbErr { F e }
        T page → {
            : i kind . page kind
            ( page_free page )
            ^ @ !i NurlDbErr { T kind }
        }
    }
}

@ __page_btree_append_leaf_entries PageBtree tree i page_id ( Vec PageBtreeEntry ) out → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !v NurlDbErr { F e }
        T page → {
            ? != . page kind ( page_kind_leaf ) {
                ( page_free page )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload out )
            ( page_free page )
            ^ dec
        }
    }
}

@ __page_btree_append_internal_children PageBtree tree i page_id ( Vec PageBtreeChild ) out → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !v NurlDbErr { F e }
        T page → {
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !v NurlDbErr { F e }
                T children → {
                    : ~ i k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
                        ?? got {
                            T child → ( vec_push [PageBtreeChild] out @ PageBtreeChild { . child page_id ( __page_bytes_clone . child first_key ) } )
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ __page_btree_leaf_pair_mergeable PageBtree tree i left_page_id i right_page_id → !b NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr left_r ( __page_btree_append_leaf_entries tree left_page_id entries )
    ?? left_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !b NurlDbErr { F e }
        }
        T _ → {}
    }
    : !v NurlDbErr right_r ( __page_btree_append_leaf_entries tree right_page_id entries )
    ?? right_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !b NurlDbErr { F e }
        }
        T _ → {}
    }
    : b fits ( __page_btree_leaf_payload_fits tree entries )
    ( __page_btree_entries_free entries )
    ^ @ !b NurlDbErr { T fits }
}

@ __page_btree_internal_pair_mergeable PageBtree tree i left_page_id i right_page_id → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : !v NurlDbErr left_r ( __page_btree_append_internal_children tree left_page_id children )
    ?? left_r {
        F e → {
            ( __page_btree_children_free children )
            ^ @ !b NurlDbErr { F e }
        }
        T _ → {}
    }
    : !v NurlDbErr right_r ( __page_btree_append_internal_children tree right_page_id children )
    ?? right_r {
        F e → {
            ( __page_btree_children_free children )
            ^ @ !b NurlDbErr { F e }
        }
        T _ → {}
    }
    : b fits ( __page_btree_internal_payload_fits children . st page_size )
    ( __page_btree_children_free children )
    ^ @ !b NurlDbErr { T fits }
}

@ __page_btree_child_pair_mergeable PageBtree tree PageBtreeChild left PageBtreeChild right → !b NurlDbErr {
    : !i NurlDbErr left_kind_r ( __page_btree_page_kind_for_id tree . left page_id )
    ?? left_kind_r {
        F e → ^ @ !b NurlDbErr { F e }
        T left_kind → {
            : !i NurlDbErr right_kind_r ( __page_btree_page_kind_for_id tree . right page_id )
            ?? right_kind_r {
                F e → ^ @ !b NurlDbErr { F e }
                T right_kind → {
                    ? != left_kind right_kind { ^ @ !b NurlDbErr { T F } } {}
                    ? == left_kind ( page_kind_leaf ) {
                        ^ ( __page_btree_leaf_pair_mergeable tree . left page_id . right page_id )
                    } {}
                    ? == left_kind ( page_kind_internal ) {
                        ^ ( __page_btree_internal_pair_mergeable tree . left page_id . right page_id )
                    } {}
                    ^ @ !b NurlDbErr { T F }
                }
            }
        }
    }
}

@ __page_btree_try_merge_leaf_pair PageBtree tree ( Vec PageBtreeChild ) children i left_idx i right_idx ( Vec i ) retired_ids → !b NurlDbErr {
    : i n ( vec_len [PageBtreeChild] children )
    ? | < left_idx 0 >= right_idx n {
        ^ @ !b NurlDbErr { T F }
    } {}
    : ?PageBtreeChild left_opt ( vec_get [PageBtreeChild] children left_idx )
    : ?PageBtreeChild right_opt ( vec_get [PageBtreeChild] children right_idx )
    ?? left_opt {
        F _ → ^ @ !b NurlDbErr { T F }
        T left → ?? right_opt {
            F _ → ^ @ !b NurlDbErr { T F }
            T right → {
                : !i NurlDbErr left_kind_r ( __page_btree_page_kind_for_id tree . left page_id )
                ?? left_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T left_kind → ? != left_kind ( page_kind_leaf ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : !i NurlDbErr right_kind_r ( __page_btree_page_kind_for_id tree . right page_id )
                ?? right_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T right_kind → ? != right_kind ( page_kind_leaf ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : ( Vec PageBtreeEntry ) merged ( vec_new [PageBtreeEntry] )
                : !v NurlDbErr left_entries ( __page_btree_append_leaf_entries tree . left page_id merged )
                ?? left_entries {
                    F e → {
                        ( __page_btree_entries_free merged )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : !v NurlDbErr right_entries ( __page_btree_append_leaf_entries tree . right page_id merged )
                ?? right_entries {
                    F e → {
                        ( __page_btree_entries_free merged )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                ? ! ( __page_btree_leaf_payload_fits tree merged ) {
                    ( __page_btree_entries_free merged )
                    ^ @ !b NurlDbErr { T F }
                } {}
                : !( Vec i ) NurlDbErr left_ids_r ( __page_btree_collect_subtree_page_ids tree . left page_id )
                ?? left_ids_r {
                    F e → {
                        ( __page_btree_entries_free merged )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T left_ids → {
                        : !( Vec i ) NurlDbErr right_ids_r ( __page_btree_collect_subtree_page_ids tree . right page_id )
                        ?? right_ids_r {
                            F e → {
                                ( vec_free [i] left_ids )
                                ( __page_btree_entries_free merged )
                                ^ @ !b NurlDbErr { F e }
                            }
                            T right_ids → {
                                : !PageBtreeChild NurlDbErr merged_child_r ( __page_btree_make_leaf_child tree merged 0 ( vec_len [PageBtreeEntry] merged ) )
                                ( __page_btree_entries_free merged )
                                ?? merged_child_r {
                                    F e → {
                                        ( vec_free [i] left_ids )
                                        ( vec_free [i] right_ids )
                                        ^ @ !b NurlDbErr { F e }
                                    }
                                    T merged_child → {
                                        : ?PageBtreeChild old_right ( vec_remove [PageBtreeChild] children right_idx )
                                        ?? old_right { T c → ( __page_btree_child_free c ) F _ → {} }
                                        : ?PageBtreeChild old_left ( vec_remove [PageBtreeChild] children left_idx )
                                        ?? old_left { T c → ( __page_btree_child_free c ) F _ → {} }
                                        : b _ ( vec_insert [PageBtreeChild] children left_idx merged_child )
                                        ( __page_btree_page_ids_append retired_ids left_ids )
                                        ( __page_btree_page_ids_append retired_ids right_ids )
                                        ( vec_free [i] left_ids )
                                        ( vec_free [i] right_ids )
                                        ^ @ !b NurlDbErr { T T }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_redistribution_split PageBtree tree ( Vec PageBtreeEntry ) entries → i {
    : i n ( vec_len [PageBtreeEntry] entries )
    ? <= n 1 { ^ 0 } {}
    : i preferred / + n 1 2
    ? & ( __page_btree_leaf_payload_range_fits tree entries 0 preferred ) ( __page_btree_leaf_payload_range_fits tree entries preferred n ) {
        ^ preferred
    } {}
    : ~ i k 1
    ~ < k n {
        ? & ( __page_btree_leaf_payload_range_fits tree entries 0 k ) ( __page_btree_leaf_payload_range_fits tree entries k n ) {
            ^ k
        } {}
        = k + k 1
    }
    ^ 0
}

@ __page_btree_try_redistribute_leaf_pair PageBtree tree ( Vec PageBtreeChild ) children i left_idx i right_idx ( Vec i ) retired_ids → !b NurlDbErr {
    : i n ( vec_len [PageBtreeChild] children )
    ? | < left_idx 0 >= right_idx n {
        ^ @ !b NurlDbErr { T F }
    } {}
    : ?PageBtreeChild left_opt ( vec_get [PageBtreeChild] children left_idx )
    : ?PageBtreeChild right_opt ( vec_get [PageBtreeChild] children right_idx )
    ?? left_opt {
        F _ → ^ @ !b NurlDbErr { T F }
        T left → ?? right_opt {
            F _ → ^ @ !b NurlDbErr { T F }
            T right → {
                : !i NurlDbErr left_kind_r ( __page_btree_page_kind_for_id tree . left page_id )
                ?? left_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T left_kind → ? != left_kind ( page_kind_leaf ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : !i NurlDbErr right_kind_r ( __page_btree_page_kind_for_id tree . right page_id )
                ?? right_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T right_kind → ? != right_kind ( page_kind_leaf ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : ( Vec PageBtreeEntry ) combined ( vec_new [PageBtreeEntry] )
                : !v NurlDbErr left_entries ( __page_btree_append_leaf_entries tree . left page_id combined )
                ?? left_entries {
                    F e → {
                        ( __page_btree_entries_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : !v NurlDbErr right_entries ( __page_btree_append_leaf_entries tree . right page_id combined )
                ?? right_entries {
                    F e → {
                        ( __page_btree_entries_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : i split ( __page_btree_redistribution_split tree combined )
                ? <= split 0 {
                    ( __page_btree_entries_free combined )
                    ^ @ !b NurlDbErr { T F }
                } {}
                : !( Vec i ) NurlDbErr left_ids_r ( __page_btree_collect_subtree_page_ids tree . left page_id )
                ?? left_ids_r {
                    F e → {
                        ( __page_btree_entries_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T left_ids → {
                        : !( Vec i ) NurlDbErr right_ids_r ( __page_btree_collect_subtree_page_ids tree . right page_id )
                        ?? right_ids_r {
                            F e → {
                                ( vec_free [i] left_ids )
                                ( __page_btree_entries_free combined )
                                ^ @ !b NurlDbErr { F e }
                            }
                            T right_ids → {
                                : !PageBtreeChild NurlDbErr new_left_r ( __page_btree_make_leaf_child tree combined 0 split )
                                ?? new_left_r {
                                    F e → {
                                        ( vec_free [i] left_ids )
                                        ( vec_free [i] right_ids )
                                        ( __page_btree_entries_free combined )
                                        ^ @ !b NurlDbErr { F e }
                                    }
                                    T new_left → {
                                        : !PageBtreeChild NurlDbErr new_right_r ( __page_btree_make_leaf_child tree combined split ( vec_len [PageBtreeEntry] combined ) )
                                        ( __page_btree_entries_free combined )
                                        ?? new_right_r {
                                            F e → {
                                                ( __page_btree_child_free new_left )
                                                ( vec_free [i] left_ids )
                                                ( vec_free [i] right_ids )
                                                ^ @ !b NurlDbErr { F e }
                                            }
                                            T new_right → {
                                                : ?PageBtreeChild old_right ( vec_remove [PageBtreeChild] children right_idx )
                                                ?? old_right { T c → ( __page_btree_child_free c ) F _ → {} }
                                                : ?PageBtreeChild old_left ( vec_remove [PageBtreeChild] children left_idx )
                                                ?? old_left { T c → ( __page_btree_child_free c ) F _ → {} }
                                                : b _left ( vec_insert [PageBtreeChild] children left_idx new_left )
                                                : b _right ( vec_insert [PageBtreeChild] children + left_idx 1 new_right )
                                                ( __page_btree_page_ids_append retired_ids left_ids )
                                                ( __page_btree_page_ids_append retired_ids right_ids )
                                                ( vec_free [i] left_ids )
                                                ( vec_free [i] right_ids )
                                                ^ @ !b NurlDbErr { T T }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_internal_redistribution_split PageBtree tree ( Vec PageBtreeChild ) children → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : i n ( vec_len [PageBtreeChild] children )
    ? <= n 1 { ^ 0 } {}
    : i preferred / + n 1 2
    ? & ( __page_btree_internal_payload_range_fits children 0 preferred . st page_size ) ( __page_btree_internal_payload_range_fits children preferred n . st page_size ) {
        ^ preferred
    } {}
    : ~ i k 1
    ~ < k n {
        ? & ( __page_btree_internal_payload_range_fits children 0 k . st page_size ) ( __page_btree_internal_payload_range_fits children k n . st page_size ) {
            ^ k
        } {}
        = k + k 1
    }
    ^ 0
}

@ __page_btree_try_merge_internal_pair PageBtree tree ( Vec PageBtreeChild ) children i left_idx i right_idx ( Vec i ) retired_ids → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : i n ( vec_len [PageBtreeChild] children )
    ? | < left_idx 0 >= right_idx n {
        ^ @ !b NurlDbErr { T F }
    } {}
    : ?PageBtreeChild left_opt ( vec_get [PageBtreeChild] children left_idx )
    : ?PageBtreeChild right_opt ( vec_get [PageBtreeChild] children right_idx )
    ?? left_opt {
        F _ → ^ @ !b NurlDbErr { T F }
        T left → ?? right_opt {
            F _ → ^ @ !b NurlDbErr { T F }
            T right → {
                : !i NurlDbErr left_kind_r ( __page_btree_page_kind_for_id tree . left page_id )
                ?? left_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T left_kind → ? != left_kind ( page_kind_internal ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : !i NurlDbErr right_kind_r ( __page_btree_page_kind_for_id tree . right page_id )
                ?? right_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T right_kind → ? != right_kind ( page_kind_internal ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : ( Vec PageBtreeChild ) combined ( vec_new [PageBtreeChild] )
                : !v NurlDbErr left_children ( __page_btree_append_internal_children tree . left page_id combined )
                ?? left_children {
                    F e → {
                        ( __page_btree_children_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : !v NurlDbErr right_children ( __page_btree_append_internal_children tree . right page_id combined )
                ?? right_children {
                    F e → {
                        ( __page_btree_children_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                ? ! ( __page_btree_internal_payload_fits combined . st page_size ) {
                    ( __page_btree_children_free combined )
                    ^ @ !b NurlDbErr { T F }
                } {}
                : !PageBtreeChild NurlDbErr merged_child_r ( __page_btree_make_internal_child tree combined 0 ( vec_len [PageBtreeChild] combined ) )
                ( __page_btree_children_free combined )
                ?? merged_child_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T merged_child → {
                        : i left_page_id . left page_id
                        : i right_page_id . right page_id
                        : ?PageBtreeChild old_right ( vec_remove [PageBtreeChild] children right_idx )
                        ?? old_right { T c → ( __page_btree_child_free c ) F _ → {} }
                        : ?PageBtreeChild old_left ( vec_remove [PageBtreeChild] children left_idx )
                        ?? old_left { T c → ( __page_btree_child_free c ) F _ → {} }
                        : b _ ( vec_insert [PageBtreeChild] children left_idx merged_child )
                        ( vec_push [i] retired_ids left_page_id )
                        ( vec_push [i] retired_ids right_page_id )
                        ^ @ !b NurlDbErr { T T }
                    }
                }
            }
        }
    }
}

@ __page_btree_try_redistribute_internal_pair PageBtree tree ( Vec PageBtreeChild ) children i left_idx i right_idx ( Vec i ) retired_ids → !b NurlDbErr {
    : i n ( vec_len [PageBtreeChild] children )
    ? | < left_idx 0 >= right_idx n {
        ^ @ !b NurlDbErr { T F }
    } {}
    : ?PageBtreeChild left_opt ( vec_get [PageBtreeChild] children left_idx )
    : ?PageBtreeChild right_opt ( vec_get [PageBtreeChild] children right_idx )
    ?? left_opt {
        F _ → ^ @ !b NurlDbErr { T F }
        T left → ?? right_opt {
            F _ → ^ @ !b NurlDbErr { T F }
            T right → {
                : !i NurlDbErr left_kind_r ( __page_btree_page_kind_for_id tree . left page_id )
                ?? left_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T left_kind → ? != left_kind ( page_kind_internal ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : !i NurlDbErr right_kind_r ( __page_btree_page_kind_for_id tree . right page_id )
                ?? right_kind_r {
                    F e → ^ @ !b NurlDbErr { F e }
                    T right_kind → ? != right_kind ( page_kind_internal ) { ^ @ !b NurlDbErr { T F } } {}
                }
                : ( Vec PageBtreeChild ) combined ( vec_new [PageBtreeChild] )
                : !v NurlDbErr left_children ( __page_btree_append_internal_children tree . left page_id combined )
                ?? left_children {
                    F e → {
                        ( __page_btree_children_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : !v NurlDbErr right_children ( __page_btree_append_internal_children tree . right page_id combined )
                ?? right_children {
                    F e → {
                        ( __page_btree_children_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : i split ( __page_btree_internal_redistribution_split tree combined )
                ? <= split 0 {
                    ( __page_btree_children_free combined )
                    ^ @ !b NurlDbErr { T F }
                } {}
                : !PageBtreeChild NurlDbErr new_left_r ( __page_btree_make_internal_child tree combined 0 split )
                ?? new_left_r {
                    F e → {
                        ( __page_btree_children_free combined )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T new_left → {
                        : !PageBtreeChild NurlDbErr new_right_r ( __page_btree_make_internal_child tree combined split ( vec_len [PageBtreeChild] combined ) )
                        ( __page_btree_children_free combined )
                        ?? new_right_r {
                            F e → {
                                ( __page_btree_child_free new_left )
                                ^ @ !b NurlDbErr { F e }
                            }
                            T new_right → {
                                : i left_page_id . left page_id
                                : i right_page_id . right page_id
                                : ?PageBtreeChild old_right ( vec_remove [PageBtreeChild] children right_idx )
                                ?? old_right { T c → ( __page_btree_child_free c ) F _ → {} }
                                : ?PageBtreeChild old_left ( vec_remove [PageBtreeChild] children left_idx )
                                ?? old_left { T c → ( __page_btree_child_free c ) F _ → {} }
                                : b _left ( vec_insert [PageBtreeChild] children left_idx new_left )
                                : b _right ( vec_insert [PageBtreeChild] children + left_idx 1 new_right )
                                ( vec_push [i] retired_ids left_page_id )
                                ( vec_push [i] retired_ids right_page_id )
                                ^ @ !b NurlDbErr { T T }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_try_merge_leaf_sibling PageBtree tree ( Vec PageBtreeChild ) children i idx ( Vec i ) retired_ids → !b NurlDbErr {
    : i n ( vec_len [PageBtreeChild] children )
    ? | < idx 0 >= idx n {
        ^ @ !b NurlDbErr { T F }
    } {}
    ? > idx 0 {
        : !b NurlDbErr left_r ( __page_btree_try_merge_leaf_pair tree children - idx 1 idx retired_ids )
        ?? left_r {
            F e → ^ @ !b NurlDbErr { F e }
            T merged → ? merged { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ? < + idx 1 n {
        : !b NurlDbErr right_r ( __page_btree_try_merge_leaf_pair tree children idx + idx 1 retired_ids )
        ?? right_r {
            F e → ^ @ !b NurlDbErr { F e }
            T merged → ? merged { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ? > idx 0 {
        : !b NurlDbErr left_balance_r ( __page_btree_try_redistribute_leaf_pair tree children - idx 1 idx retired_ids )
        ?? left_balance_r {
            F e → ^ @ !b NurlDbErr { F e }
            T balanced → ? balanced { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ? < + idx 1 n {
        : !b NurlDbErr right_balance_r ( __page_btree_try_redistribute_leaf_pair tree children idx + idx 1 retired_ids )
        ?? right_balance_r {
            F e → ^ @ !b NurlDbErr { F e }
            T balanced → ? balanced { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ^ @ !b NurlDbErr { T F }
}

@ __page_btree_try_rebalance_internal_sibling PageBtree tree ( Vec PageBtreeChild ) children i idx ( Vec i ) retired_ids → !b NurlDbErr {
    : i n ( vec_len [PageBtreeChild] children )
    ? | < idx 0 >= idx n {
        ^ @ !b NurlDbErr { T F }
    } {}
    ? > idx 0 {
        : !b NurlDbErr left_merge_r ( __page_btree_try_merge_internal_pair tree children - idx 1 idx retired_ids )
        ?? left_merge_r {
            F e → ^ @ !b NurlDbErr { F e }
            T merged → ? merged { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ? < + idx 1 n {
        : !b NurlDbErr right_merge_r ( __page_btree_try_merge_internal_pair tree children idx + idx 1 retired_ids )
        ?? right_merge_r {
            F e → ^ @ !b NurlDbErr { F e }
            T merged → ? merged { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ? > idx 0 {
        : !b NurlDbErr left_balance_r ( __page_btree_try_redistribute_internal_pair tree children - idx 1 idx retired_ids )
        ?? left_balance_r {
            F e → ^ @ !b NurlDbErr { F e }
            T balanced → ? balanced { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ? < + idx 1 n {
        : !b NurlDbErr right_balance_r ( __page_btree_try_redistribute_internal_pair tree children idx + idx 1 retired_ids )
        ?? right_balance_r {
            F e → ^ @ !b NurlDbErr { F e }
            T balanced → ? balanced { ^ @ !b NurlDbErr { T T } } {}
        }
    } {}
    ^ @ !b NurlDbErr { T F }
}

@ __page_btree_try_rebalance_sibling PageBtree tree ( Vec PageBtreeChild ) children i idx ( Vec i ) retired_ids → !b NurlDbErr {
    : !b NurlDbErr leaf_r ( __page_btree_try_merge_leaf_sibling tree children idx retired_ids )
    ?? leaf_r {
        F e → ^ @ !b NurlDbErr { F e }
        T changed → ? changed { ^ @ !b NurlDbErr { T T } } {}
    }
    ^ ( __page_btree_try_rebalance_internal_sibling tree children idx retired_ids )
}

@ __page_btree_delete_leaf_collapse_cow PageBtree tree i page_id Page page ( Vec u ) key → !PageBtreeDeleteResult NurlDbErr {
    : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
    : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
    ?? dec {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
        }
        T _ → {}
    }
    : b removed ( __page_btree_entries_delete entries key )
    ? ! removed {
        ( __page_btree_entries_free entries )
        ^ @ !PageBtreeDeleteResult NurlDbErr { T ( __page_btree_delete_not_found ) }
    } {}
    ? <= ( vec_len [PageBtreeEntry] entries ) 0 {
        ( __page_btree_entries_free entries )
        : !( Vec i ) NurlDbErr retire_empty ( __page_btree_collect_subtree_page_ids tree page_id )
        ?? retire_empty {
            F e → ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
            T ids → ^ @ !PageBtreeDeleteResult NurlDbErr { T ( __page_btree_delete_pruned ids ) }
        }
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf_for_tree tree entries 0 ( vec_len [PageBtreeEntry] entries ) )
    ?? payload_r {
        F e → {
            ( __page_btree_entries_free entries )
            ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
        }
        T payload → {
            : i new_page_id ( __page_btree_take_page_id tree )
            : Page new_page @ Page { new_page_id ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty ( page_btree_cache tree ) new_page )
            ( vec_free [u] payload )
            ?? put_r {
                F e → {
                    ( __page_btree_entries_free entries )
                    ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                }
                T _ → {}
            }
            : ?PageBtreeEntry first_opt ( vec_get [PageBtreeEntry] entries 0 )
            : ( Vec u ) first_key ( vec_new [u] )
            ?? first_opt {
                T first → {
                    ( vec_free [u] first_key )
                    = first_key ( __page_bytes_clone . first key )
                }
                F _ → {}
            }
            ( __page_btree_entries_free entries )
            : !( Vec i ) NurlDbErr retire_r ( __page_btree_collect_subtree_page_ids tree page_id )
            ?? retire_r {
                F e → {
                    ( vec_free [u] first_key )
                    ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                }
                T ids → ^ @ !PageBtreeDeleteResult NurlDbErr { T @ PageBtreeDeleteResult { T F new_page_id first_key ids } }
            }
        }
    }
}

@ __page_btree_delete_collapse_from_children PageBtree tree i page_id ( Vec PageBtreeChild ) children b allow_compress → !PageBtreeDeleteResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : i count ( vec_len [PageBtreeChild] children )
    ? <= count 0 {
        ^ @ !PageBtreeDeleteResult NurlDbErr { T ( __page_btree_delete_pruned ( __page_btree_page_ids_single page_id ) ) }
    } {}
    ? allow_compress {
        ? == count 1 {
            : ?PageBtreeChild only_opt ( vec_get [PageBtreeChild] children 0 )
            ?? only_opt {
                T only → {
                    ^ @ !PageBtreeDeleteResult NurlDbErr { T @ PageBtreeDeleteResult { T F . only page_id ( __page_bytes_clone . only first_key ) ( __page_btree_page_ids_single page_id ) } }
                }
                F _ → ^ @ !PageBtreeDeleteResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        } {}
    } {}
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_internal children . st page_size )
    ?? payload_r {
        F e → ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
        T payload → {
            : i new_page_id ( __page_btree_take_page_id tree )
            : Page new_page @ Page { new_page_id ( page_kind_internal ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache new_page )
            ( vec_free [u] payload )
            ?? put_r {
                F e → ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                T _ → {}
            }
            : ?PageBtreeChild first_child ( vec_get [PageBtreeChild] children 0 )
            ?? first_child {
                T fc → {
                    ^ @ !PageBtreeDeleteResult NurlDbErr { T @ PageBtreeDeleteResult { T F new_page_id ( __page_bytes_clone . fc first_key ) ( __page_btree_page_ids_single page_id ) } }
                }
                F _ → ^ @ !PageBtreeDeleteResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            }
        }
    }
}

@ __page_btree_delete_collapse_page PageBtree tree i page_id ( Vec u ) key b allow_compress → !PageBtreeDeleteResult NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !PageBtreeDeleteResult NurlDbErr leaf_r ( __page_btree_delete_leaf_collapse_cow tree page_id page key )
                ( page_free page )
                ^ leaf_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !PageBtreeDeleteResult NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                T children → {
                    : i idx ( __page_btree_child_index_for_key children key )
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children idx )
                    ?? child_opt {
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ !PageBtreeDeleteResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                        T child → {
                            : !PageBtreeDeleteResult NurlDbErr del_r ( __page_btree_delete_collapse_page tree . child page_id key F )
                            ?? del_r {
                                F e → {
                                    ( __page_btree_children_free children )
                                    ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                                }
                                T del → {
                                    ? ! . del removed {
                                        ( __page_btree_delete_result_free del )
                                        ( __page_btree_children_free children )
                                        ^ @ !PageBtreeDeleteResult NurlDbErr { T ( __page_btree_delete_not_found ) }
                                    } {}
                                    : ?PageBtreeChild old_child ( vec_remove [PageBtreeChild] children idx )
                                    ?? old_child { T c → ( __page_btree_child_free c ) F _ → {} }
                                    ? . del pruned {
                                        : i after_count ( vec_len [PageBtreeChild] children )
                                        ? > after_count 1 {
                                            : ~ i rebalance_idx idx
                                            ? >= rebalance_idx after_count { = rebalance_idx - after_count 1 } {}
                                            : !b NurlDbErr prune_merge_r ( __page_btree_try_rebalance_sibling tree children rebalance_idx . del retired_ids )
                                            ?? prune_merge_r {
                                                F e → {
                                                    ( __page_btree_delete_result_free del )
                                                    ( __page_btree_children_free children )
                                                    ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                                                }
                                                T _ → {}
                                            }
                                        } {}
                                    } {
                                        : b _ ( vec_insert [PageBtreeChild] children idx @ PageBtreeChild { . del page_id ( __page_bytes_clone . del first_key ) } )
                                        : !b NurlDbErr merge_r ( __page_btree_try_rebalance_sibling tree children idx . del retired_ids )
                                        ?? merge_r {
                                            F e → {
                                                ( __page_btree_delete_result_free del )
                                                ( __page_btree_children_free children )
                                                ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                                            }
                                            T _ → {}
                                        }
                                    }
                                    : !PageBtreeDeleteResult NurlDbErr out_r ( __page_btree_delete_collapse_from_children tree page_id children allow_compress )
                                    ( __page_btree_children_free children )
                                    ?? out_r {
                                        F e → {
                                            ( __page_btree_delete_result_free del )
                                            ^ @ !PageBtreeDeleteResult NurlDbErr { F e }
                                        }
                                        T out → {
                                            ( __page_btree_page_ids_append . out retired_ids . del retired_ids )
                                            ( __page_btree_delete_result_free del )
                                            ^ @ !PageBtreeDeleteResult NurlDbErr { T out }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@ __page_btree_delete_collapse_cow PageBtree tree ( Vec u ) key → !b NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !PageBtreeDeleteResult NurlDbErr del_r ( __page_btree_delete_collapse_page tree . st root_page_id key T )
    ?? del_r {
        F e → ^ @ !b NurlDbErr { F e }
        T del → {
            ? ! . del removed {
                ( __page_btree_delete_result_free del )
                ^ @ !b NurlDbErr { T F }
            } {}
            ? . del pruned {
                : !v NurlDbErr reset_r ( __page_btree_reset_empty_root tree )
                ?? reset_r {
                    F e → {
                        ( __page_btree_delete_result_free del )
                        ^ @ !b NurlDbErr { F e }
                    }
                    T _ → {
                        ( __page_btree_retire_page_ids tree . del retired_ids )
                        ( __page_btree_delete_result_free del )
                        ^ @ !b NurlDbErr { T T }
                    }
                }
            } {}
            = . st root_page_id . del page_id
            ( __page_btree_retire_page_ids tree . del retired_ids )
            ( __page_btree_delete_result_free del )
            ^ @ !b NurlDbErr { T T }
        }
    }
}

@ __page_btree_height_page PageBtree tree i page_id → !i NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !i NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                ( page_free page )
                ^ @ !i NurlDbErr { T 1 }
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !i NurlDbErr { F e }
                T children → {
                    : ~ i max_child 0
                    : ~ i expected_child_height 0
                    : ~ i k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
                        ?? got {
                            T child → {
                                : !i NurlDbErr h_r ( __page_btree_height_page tree . child page_id )
                                ?? h_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !i NurlDbErr { F e }
                                    }
                                    T h → ? > h max_child { = max_child h } {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !i NurlDbErr { T + max_child 1 }
                }
            }
        }
    }
}

pub @ page_btree_height PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !i NurlDbErr h_r ( __page_btree_height_page tree . st root_page_id )
    ?? h_r { T h → ^ h F _ → {} }
    ^ 0
}

@ __page_btree_max_leaf_entries_page PageBtree tree i page_id → !i NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !i NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
                : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
                ( page_free page )
                ?? dec {
                    F e → {
                        ( __page_btree_entries_free entries )
                        ^ @ !i NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : i count ( vec_len [PageBtreeEntry] entries )
                ( __page_btree_entries_free entries )
                ^ @ !i NurlDbErr { T count }
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !i NurlDbErr { F e }
                T children → {
                    : ~ i max_child 0
                    : ~ i k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
                        ?? got {
                            T child → {
                                : !i NurlDbErr child_r ( __page_btree_max_leaf_entries_page tree . child page_id )
                                ?? child_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !i NurlDbErr { F e }
                                    }
                                    T child_max → ? > child_max max_child { = max_child child_max } {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !i NurlDbErr { T max_child }
                }
            }
        }
    }
}

pub @ page_btree_max_leaf_entries PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !i NurlDbErr max_r ( __page_btree_max_leaf_entries_page tree . st root_page_id )
    ?? max_r { T n → ^ n F _ → {} }
    ^ 0
}

@ __page_btree_first_key_page PageBtree tree i page_id → !( Vec u ) NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !( Vec u ) NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !( Vec u ) NurlDbErr first_r ( __page_btree_leaf_first_key_from_payload . page payload )
                ( page_free page )
                ^ first_r
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !( Vec u ) NurlDbErr { F e }
                T children → {
                    ? == ( vec_len [PageBtreeChild] children ) 0 {
                        ( __page_btree_children_free children )
                        ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    } {}
                    : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children 0 )
                    ?? child_opt {
                        T child → {
                            : ! ( Vec u ) NurlDbErr key_r ( __page_btree_first_key_page tree . child page_id )
                            ( __page_btree_children_free children )
                            ^ key_r
                        }
                        F _ → {}
                    }
                    ( __page_btree_children_free children )
                    ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                }
            }
        }
    }
}

@ __page_btree_verify_page PageBtree tree i page_id → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !v NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
                : !v NurlDbErr dec ( __page_btree_decode_leaf_for_tree_into tree . page payload entries )
                ( page_free page )
                ?? dec {
                    F e → {
                        ( __page_btree_entries_free entries )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : ~ i k 1
                ~ < k ( vec_len [PageBtreeEntry] entries ) {
                    : ?PageBtreeEntry prev ( vec_get [PageBtreeEntry] entries - k 1 )
                    : ?PageBtreeEntry cur ( vec_get [PageBtreeEntry] entries k )
                    ?? prev {
                        T p → ?? cur {
                            T c → ? >= ( __page_bytes_cmp . p key . c key ) 0 {
                                ( __page_btree_entries_free entries )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            } {}
                            F _ → {}
                        }
                        F _ → {}
                    }
                    = k + k 1
                }
                ( __page_btree_entries_free entries )
                ^ @ !v NurlDbErr { T 0 }
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !v NurlDbErr { F e }
                T children → {
                    ? == ( vec_len [PageBtreeChild] children ) 0 {
                        ( __page_btree_children_free children )
                        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    } {}
                    : ?PageBtreeChild first_height_child ( vec_get [PageBtreeChild] children 0 )
                    : ~ i expected_child_height 0
                    ?? first_height_child {
                        T first_child_for_height → {
                            : !i NurlDbErr first_height_r ( __page_btree_height_page tree . first_child_for_height page_id )
                            ?? first_height_r {
                                F e → {
                                    ( __page_btree_children_free children )
                                    ^ @ !v NurlDbErr { F e }
                                }
                                T h → = expected_child_height h
                            }
                        }
                        F _ → {
                            ( __page_btree_children_free children )
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        }
                    }
                    : ~ i k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
                        ?? got {
                            T child → {
                                ? > k 0 {
                                    : ?PageBtreeChild prev ( vec_get [PageBtreeChild] children - k 1 )
                                    ?? prev {
                                        T p → ? >= ( __page_bytes_cmp . p first_key . child first_key ) 0 {
                                            ( __page_btree_children_free children )
                                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                        } {}
                                        F _ → {}
                                    }
                                } {}
                                : !( Vec u ) NurlDbErr first_r ( __page_btree_first_key_page tree . child page_id )
                                ?? first_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T actual → {
                                        ? != ( __page_bytes_cmp actual . child first_key ) 0 {
                                            ( vec_free [u] actual )
                                            ( __page_btree_children_free children )
                                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                        } {}
                                        ( vec_free [u] actual )
                                    }
                                }
                                : !i NurlDbErr child_height_r ( __page_btree_height_page tree . child page_id )
                                ?? child_height_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T child_height → {
                                        ? != child_height expected_child_height {
                                            ( __page_btree_children_free children )
                                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                        } {}
                                    }
                                }
                                : !v NurlDbErr child_v ( __page_btree_verify_page tree . child page_id )
                                ?? child_v {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ __page_btree_verify_space_policy_page PageBtree tree i page_id → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !v NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                ( page_free page )
                ^ @ !v NurlDbErr { T 0 }
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !v NurlDbErr { F e }
                T children → {
                    : ~ i k 1
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild prev_opt ( vec_get [PageBtreeChild] children - k 1 )
                        : ?PageBtreeChild cur_opt ( vec_get [PageBtreeChild] children k )
                        ?? prev_opt {
                            T prev → ?? cur_opt {
                                T cur → {
                                    : !b NurlDbErr mergeable_r ( __page_btree_child_pair_mergeable tree prev cur )
                                    ?? mergeable_r {
                                        F e → {
                                            ( __page_btree_children_free children )
                                            ^ @ !v NurlDbErr { F e }
                                        }
                                        T mergeable → ? mergeable {
                                            ( __page_btree_children_free children )
                                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                        } {}
                                    }
                                }
                                F _ → {}
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    = k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild child_opt ( vec_get [PageBtreeChild] children k )
                        ?? child_opt {
                            T child → {
                                : !v NurlDbErr child_r ( __page_btree_verify_space_policy_page tree . child page_id )
                                ?? child_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

@ __page_btree_id_seen ( Vec i ) seen i page_id → b {
    : ~ i k 0
    ~ < k ( vec_len [i] seen ) {
        : ?i got ( vec_get [i] seen k )
        ?? got { T id → ? == id page_id { ^ T } {} F _ → {} }
        = k + k 1
    }
    ^ F
}

@ __page_btree_collect_overflow_ids PageBtree tree i first_page_id i total_len ( Vec i ) seen → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ~ i page_id first_page_id
    : ~ i remaining total_len
    ~ > page_id 0 {
        ? ( __page_btree_id_seen seen page_id ) {
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        } {}
        ( vec_push [i] seen page_id )
        : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
        ?? page_r {
            F e → ^ @ !v NurlDbErr { F e }
            T page → {
                ? != . page kind ( page_kind_overflow ) {
                    ( page_free page )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
                } {}
                : ( Vec u ) chunk ( vec_new [u] )
                : !i NurlDbErr next_r ( __page_btree_decode_overflow_into . page payload chunk )
                : i added ( vec_len [u] chunk )
                ( vec_free [u] chunk )
                ( page_free page )
                ?? next_r {
                    F e → ^ @ !v NurlDbErr { F e }
                    T next_page_id → {
                        = remaining - remaining added
                        ? < remaining 0 {
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
                        } {}
                        = page_id next_page_id
                    }
                }
            }
        }
    }
    ? != remaining 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_btree_collect_leaf_overflow_ids PageBtree tree ( Vec u ) payload ( Vec i ) seen → !v NurlDbErr {
    ? ! ( __page_btree_leaf_magic_ok payload ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    : ?u32 count_opt ( bytes_read_u32_be payload 4 )
    : ~ i count 0
    ?? count_opt { T x → = count # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ~ i off 8
    : ~ i k 0
    ~ < k count {
        : ?u32 kn_opt ( bytes_read_u32_be payload off )
        : ~ i kn 0
        ?? kn_opt { T x → = kn # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        = off + off 4
        ? > + off kn ( vec_len [u] payload ) { ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } } } {}
        = off + off kn
        : ?u tag_opt ( vec_get [u] payload off )
        : ~ i tag 0
        ?? tag_opt { T t → = tag # i t F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        = off + off 1
        ? == tag 0 {
            : ?u32 vn_opt ( bytes_read_u32_be payload off )
            : ~ i vn 0
            ?? vn_opt { T x → = vn # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            = off + off 4
            ? > + off vn ( vec_len [u] payload ) { ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } } } {}
            = off + off vn
        } {
            ? != tag 1 { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
            : ?u32 total_opt ( bytes_read_u32_be payload off )
            : ?u64 first_opt ( bytes_read_u64_be payload + off 4 )
            : ~ i total_len 0
            : ~ i first_page_id 0
            ?? total_opt { T x → = total_len # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            ?? first_opt { T x → = first_page_id # i x F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            = off + off 12
            : !v NurlDbErr ov ( __page_btree_collect_overflow_ids tree first_page_id total_len seen )
            ?? ov { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
        }
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_btree_verify_page_ids PageBtree tree i page_id ( Vec i ) seen → !v NurlDbErr {
    ? ( __page_btree_id_seen seen page_id ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    ( vec_push [i] seen page_id )
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !v NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : !v NurlDbErr leaf_ov ( __page_btree_collect_leaf_overflow_ids tree . page payload seen )
                ( page_free page )
                ^ leaf_ov
            } {}
            ? != . page kind ( page_kind_internal ) {
                ( page_free page )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadPageType } }
            } {}
            : !( Vec PageBtreeChild ) NurlDbErr children_r ( __page_btree_decode_internal . page payload )
            ( page_free page )
            ?? children_r {
                F e → ^ @ !v NurlDbErr { F e }
                T children → {
                    : ~ i k 0
                    ~ < k ( vec_len [PageBtreeChild] children ) {
                        : ?PageBtreeChild got ( vec_get [PageBtreeChild] children k )
                        ?? got {
                            T child → {
                                : !v NurlDbErr child_r ( __page_btree_verify_page_ids tree . child page_id seen )
                                ?? child_r {
                                    F e → {
                                        ( __page_btree_children_free children )
                                        ^ @ !v NurlDbErr { F e }
                                    }
                                    T _ → {}
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( __page_btree_children_free children )
                    ^ @ !v NurlDbErr { T 0 }
                }
            }
        }
    }
}

pub @ page_btree_collect_page_ids PageBtree tree ( Vec i ) seen → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( __page_btree_verify_page_ids tree . st root_page_id seen )
}

pub @ page_btree_verify PageBtree tree → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : ( Vec i ) seen ( vec_new [i] )
    : !v NurlDbErr ids_v ( __page_btree_verify_page_ids tree . st root_page_id seen )
    ( vec_free [i] seen )
    ?? ids_v {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {}
    }
    : !v NurlDbErr root_v ( __page_btree_verify_page tree . st root_page_id )
    ?? root_v {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {}
    }
    : !( Vec PageBtreeEntry ) NurlDbErr entries_r ( page_btree_entries_snapshot tree )
    ?? entries_r {
        F e → ^ @ !v NurlDbErr { F e }
        T entries → {
            : ~ i k 1
            ~ < k ( vec_len [PageBtreeEntry] entries ) {
                : ?PageBtreeEntry prev ( vec_get [PageBtreeEntry] entries - k 1 )
                : ?PageBtreeEntry cur ( vec_get [PageBtreeEntry] entries k )
                ?? prev {
                    T p → ?? cur {
                        T c → ? >= ( __page_bytes_cmp . p key . c key ) 0 {
                            ( __page_btree_entries_free entries )
                            ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                        } {}
                        F _ → {}
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( __page_btree_entries_free entries )
        }
    }
    ^ @ !v NurlDbErr { T 0 }
}

pub @ page_btree_verify_space_policy PageBtree tree → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( __page_btree_verify_space_policy_page tree . st root_page_id )
}

pub @ page_btree_put PageBtree tree ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : !b NurlDbErr cow_r ( __page_btree_put_existing_cow tree key value )
    ?? cow_r {
        F e → ^ @ !v NurlDbErr { F e }
        T updated → ? updated { ^ @ !v NurlDbErr { T 0 } } {}
    }
    : !b NurlDbErr ins_r ( __page_btree_put_insert_no_split_cow tree key value )
    ?? ins_r {
        F e → ^ @ !v NurlDbErr { F e }
        T inserted → ? inserted { ^ @ !v NurlDbErr { T 0 } } {}
    }
    : !b NurlDbErr split_r ( __page_btree_put_insert_split_cow tree key value )
    ?? split_r {
        F e → ^ @ !v NurlDbErr { F e }
        T inserted → ? inserted { ^ @ !v NurlDbErr { T 0 } } {}
    }
    : !( Vec PageBtreeEntry ) NurlDbErr snapshot_r ( page_btree_entries_snapshot tree )
    ?? snapshot_r {
        F e → ^ @ !v NurlDbErr { F e }
        T entries → {
            ( __page_btree_entries_put entries key value )
            : !v NurlDbErr rebuilt ( __page_btree_rebuild tree entries )
            ( __page_btree_entries_free entries )
            ^ rebuilt
        }
    }
}

pub @ page_btree_delete PageBtree tree ( Vec u ) key → !b NurlDbErr {
    : !b NurlDbErr collapse_r ( __page_btree_delete_collapse_cow tree key )
    ?? collapse_r {
        F e → ^ @ !b NurlDbErr { F e }
        T removed → ? removed { ^ @ !b NurlDbErr { T T } } {}
    }
    : !b NurlDbErr cow_r ( __page_btree_delete_nonempty_cow tree key )
    ?? cow_r {
        F e → ^ @ !b NurlDbErr { F e }
        T removed → ? removed { ^ @ !b NurlDbErr { T T } } {}
    }
    : !( Vec PageBtreeEntry ) NurlDbErr snapshot_r ( page_btree_entries_snapshot tree )
    ?? snapshot_r {
        F e → ^ @ !b NurlDbErr { F e }
        T entries → {
            : b removed ( __page_btree_entries_delete entries key )
            ? ! removed {
                ( __page_btree_entries_free entries )
                ^ @ !b NurlDbErr { T F }
            } {}
            : !v NurlDbErr rebuilt ( __page_btree_rebuild tree entries )
            ( __page_btree_entries_free entries )
            ?? rebuilt {
                T _ → ^ @ !b NurlDbErr { T removed }
                F e → ^ @ !b NurlDbErr { F e }
            }
        }
    }
}

pub @ page_btree_get PageBtree tree ( Vec u ) key → ?( Vec u ) {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( __page_btree_get_from_page tree . st root_page_id key )
}

pub @ page_btree_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !i NurlDbErr count_r ( __page_btree_count_page tree . st root_page_id )
    ?? count_r {
        F _ → ^ 0
        T n → ^ n
    }
}
