// nurl-db/src/page_btree.nu — minimal v2 page-backed ordered index.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_alloc.nu`
$ `nurl-db/src/page_cache.nu`

: PageBtreeEntry {
    ( Vec u ) key
    ( Vec u ) value
}

: PageBtreeChild {
    i page_id
    ( Vec u ) first_key
}

: PageBtreeState {
    PageCache cache
    PageAllocator allocator
    i root_page_id
    i next_page_id
    i page_size
}

: PageBtree { s ctl }

@ __page_bytes_clone ( Vec u ) src → ( Vec u ) {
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

@ page_btree_entry_free PageBtreeEntry e → v {
    ( vec_free [u] . e key )
    ( vec_free [u] . e value )
}

@ __page_btree_child_free PageBtreeChild c → v {
    ( vec_free [u] . c first_key )
}

@ __page_btree_entry_clone PageBtreeEntry e → PageBtreeEntry {
    ^ @ PageBtreeEntry { ( __page_bytes_clone . e key ) ( __page_bytes_clone . e value ) }
}

@ __page_btree_entries_free ( Vec PageBtreeEntry ) entries → v {
    ( vec_free_with [PageBtreeEntry] entries \ PageBtreeEntry e → v { ( page_btree_entry_free e ) } )
}

@ __page_btree_children_free ( Vec PageBtreeChild ) children → v {
    ( vec_free_with [PageBtreeChild] children \ PageBtreeChild c → v { ( __page_btree_child_free c ) } )
}

@ __page_btree_lower_bound ( Vec PageBtreeEntry ) entries ( Vec u ) key → i {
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

@ __page_btree_encode_leaf ( Vec PageBtreeEntry ) entries i from i to i page_size → !( Vec u ) NurlDbErr {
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

@ __page_btree_encode_internal ( Vec PageBtreeChild ) children i page_size → !( Vec u ) NurlDbErr {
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

@ page_btree_new i page_size → !PageBtree NurlDbErr {
    : PageCache cache ( page_cache_new )
    : PageAllocator allocator ( page_alloc_new 1 )
    : ( Vec PageBtreeEntry ) empty_entries ( vec_new [PageBtreeEntry] )
    : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf empty_entries 0 0 page_size )
    ( vec_free [PageBtreeEntry] empty_entries )
    ?? payload_r {
        F e → {
            ( page_cache_free cache )
            ( page_alloc_free allocator )
            ^ @ !PageBtree NurlDbErr { F e }
        }
        T payload → {
            : Page root @ Page { 0 ( page_kind_leaf ) 0 payload }
            : !v NurlDbErr put_r ( page_cache_insert_dirty cache root )
            ( vec_free [u] payload )
            ?? put_r {
                F e → {
                    ( page_cache_free cache )
                    ( page_alloc_free allocator )
                    ^ @ !PageBtree NurlDbErr { F e }
                }
                T _ → {
                    : *PageBtreeState st # *PageBtreeState ( nurl_alloc Z PageBtreeState )
                    = . st cache cache
                    = . st allocator allocator
                    = . st root_page_id 0
                    = . st next_page_id 1
                    = . st page_size page_size
                    ^ @ !PageBtree NurlDbErr { T @ PageBtree { # s st } }
                }
            }
        }
    }
}

@ page_btree_free PageBtree tree → v {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ( page_cache_free . st cache )
    ( page_alloc_free . st allocator )
    ( nurl_free . tree ctl )
}

@ page_btree_cache PageBtree tree → PageCache {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ . st cache
}

@ page_btree_root_kind PageBtree tree → i {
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

@ page_btree_page_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_cache_len . st cache )
}

@ page_btree_root_page_id PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ . st root_page_id
}

@ page_btree_next_page_id PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_alloc_next_id . st allocator )
}

@ page_btree_free_page_count PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_alloc_free_count . st allocator )
}

@ __page_btree_take_page_id PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : i page_id ( page_alloc_take . st allocator )
    = . st next_page_id ( page_alloc_next_id . st allocator )
    ^ page_id
}

@ page_btree_flush_dirty PageBtree tree PageFile pf → !i NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ^ ( page_cache_flush_dirty . st cache pf )
}

@ page_btree_load_from_page_file PageBtree tree PageFile pf i root_page_id i next_page_id i checkpoint_lsn → !v NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    ( page_cache_free . st cache )
    = . st cache ( page_cache_new )
    ( page_alloc_reset . st allocator next_page_id )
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
                ( page_free root )
                ^ @ !v NurlDbErr { T 0 }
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
                : !v NurlDbErr dec ( __page_btree_decode_leaf_into . root payload out )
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

@ page_btree_entries_snapshot PageBtree tree → !( Vec PageBtreeEntry ) NurlDbErr {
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
    ( page_cache_free . st cache )
    = . st cache ( page_cache_new )
    ( page_alloc_reset . st allocator 1 )
    = . st next_page_id 1
    : i count ( vec_len [PageBtreeEntry] entries )
    ? <= count 2 {
        : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf entries 0 count . st page_size )
        ?? payload_r {
            F e → ^ @ !v NurlDbErr { F e }
            T payload → {
                : Page root @ Page { 0 ( page_kind_leaf ) 0 payload }
                : !v NurlDbErr put_r ( page_cache_insert_dirty . st cache root )
                ( vec_free [u] payload )
                ?? put_r { T _ → {} F e → ^ @ !v NurlDbErr { F e } }
                = . st root_page_id 0
                ^ @ !v NurlDbErr { T 0 }
            }
        }
    } {}

    : ( Vec PageBtreeChild ) children ( vec_new [PageBtreeChild] )
    : ~ i from 0
    ~ < from count {
        : i to + from 2
        ? > to count { = to count } {}
        : !( Vec u ) NurlDbErr payload_r ( __page_btree_encode_leaf entries from to . st page_size )
        ?? payload_r {
            F e → {
                ( __page_btree_children_free children )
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
            ^ @ !v NurlDbErr { F e }
        }
        T root_payload → {
            : Page root @ Page { 0 ( page_kind_internal ) 0 root_payload }
            : !v NurlDbErr put_root ( page_cache_insert_dirty . st cache root )
            ( vec_free [u] root_payload )
            ( __page_btree_children_free children )
            ?? put_root {
                T _ → {
                    = . st root_page_id 0
                    ^ @ !v NurlDbErr { T 0 }
                }
                F e → ^ @ !v NurlDbErr { F e }
            }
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

@ page_btree_height PageBtree tree → i {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !i NurlDbErr h_r ( __page_btree_height_page tree . st root_page_id )
    ?? h_r { T h → ^ h F _ → {} }
    ^ 0
}

@ __page_btree_first_key_page PageBtree tree i page_id → !( Vec u ) NurlDbErr {
    : *PageBtreeState st # *PageBtreeState . tree ctl
    : !Page NurlDbErr page_r ( page_cache_get_clone . st cache page_id )
    ?? page_r {
        F e → ^ @ !( Vec u ) NurlDbErr { F e }
        T page → {
            ? == . page kind ( page_kind_leaf ) {
                : ( Vec PageBtreeEntry ) entries ( vec_new [PageBtreeEntry] )
                : !v NurlDbErr dec ( __page_btree_decode_leaf_into . page payload entries )
                ( page_free page )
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
                : ?PageBtreeEntry first ( vec_get [PageBtreeEntry] entries 0 )
                ?? first {
                    T e → {
                        : ( Vec u ) key ( __page_bytes_clone . e key )
                        ( __page_btree_entries_free entries )
                        ^ @ !( Vec u ) NurlDbErr { T key }
                    }
                    F _ → {}
                }
                ( __page_btree_entries_free entries )
                ^ @ !( Vec u ) NurlDbErr { F @ NurlDbErr { DbBadFormat } }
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
                : !v NurlDbErr dec ( __page_btree_decode_leaf_into . page payload entries )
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

@ __page_btree_id_seen ( Vec i ) seen i page_id → b {
    : ~ i k 0
    ~ < k ( vec_len [i] seen ) {
        : ?i got ( vec_get [i] seen k )
        ?? got { T id → ? == id page_id { ^ T } {} F _ → {} }
        = k + k 1
    }
    ^ F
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

@ page_btree_verify PageBtree tree → !v NurlDbErr {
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

@ page_btree_put PageBtree tree ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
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

@ page_btree_delete PageBtree tree ( Vec u ) key → !b NurlDbErr {
    : !( Vec PageBtreeEntry ) NurlDbErr snapshot_r ( page_btree_entries_snapshot tree )
    ?? snapshot_r {
        F e → ^ @ !b NurlDbErr { F e }
        T entries → {
            : b removed ( __page_btree_entries_delete entries key )
            : !v NurlDbErr rebuilt ( __page_btree_rebuild tree entries )
            ( __page_btree_entries_free entries )
            ?? rebuilt {
                T _ → ^ @ !b NurlDbErr { T removed }
                F e → ^ @ !b NurlDbErr { F e }
            }
        }
    }
}

@ page_btree_get PageBtree tree ( Vec u ) key → ?( Vec u ) {
    : !( Vec PageBtreeEntry ) NurlDbErr snapshot_r ( page_btree_entries_snapshot tree )
    ?? snapshot_r {
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
        T entries → {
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
    }
}

@ page_btree_count PageBtree tree → i {
    : !( Vec PageBtreeEntry ) NurlDbErr snapshot_r ( page_btree_entries_snapshot tree )
    ?? snapshot_r {
        F _ → ^ 0
        T entries → {
            : i n ( vec_len [PageBtreeEntry] entries )
            ( __page_btree_entries_free entries )
            ^ n
        }
    }
}
