// nurl-db/src/page_catalog.nu — v2 named database catalog and checkpoint payload.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/read_result.nu`
$ `nurl-db/src/format.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/page_alloc.nu`
$ `nurl-db/src/page_btree.nu`

pub : PageCatalogDb {
    i db_id
    String name
    PageBtree tree
}

: PageCatalogState {
    i page_size
    i next_db_id
    i next_txn_id
    PageAllocator allocator
    ( Vec PageCatalogDb ) dbs
}

pub : PageCatalog { s ctl }

pub : PageCatalogKv {
    i db_id
    String db_name
    ( Vec u ) key
    ( Vec u ) value
}

@ __page_catalog_db_free PageCatalogDb db → v {
    ( string_free . db name )
    ( page_btree_free . db tree )
}

pub @ page_catalog_kv_free PageCatalogKv kv → v {
    ( string_free . kv db_name )
    ( vec_free [u] . kv key )
    ( vec_free [u] . kv value )
}

pub @ page_catalog_entries_free ( Vec PageCatalogKv ) entries → v {
    ( vec_free_with [PageCatalogKv] entries \ PageCatalogKv kv → v { ( page_catalog_kv_free kv ) } )
}

@ __page_catalog_magic_push ( Vec u ) out → v {
    ( vec_push [u] out # u 78 )
    ( vec_push [u] out # u 67 )
    ( vec_push [u] out # u 80 )
    ( vec_push [u] out # u 50 )
}

@ __page_catalog_magic_ok ( Vec u ) payload → b {
    ? < ( vec_len [u] payload ) 4 { ^ F } {}
    : *u p ( vec_data [u] payload )
    ? != # i . p 0 78 { ^ F } {}
    ? != # i . p 1 67 { ^ F } {}
    ? != # i . p 2 80 { ^ F } {}
    ? != # i . p 3 50 { ^ F } {}
    ^ T
}

pub @ page_catalog_checkpoint_version → i { ^ 1 }
pub @ page_catalog_rootmap_checkpoint_version → i { ^ 2 }
pub @ page_catalog_rootmap_global_checkpoint_version → i { ^ 3 }
pub @ page_catalog_rootmap_freelist_checkpoint_version → i { ^ 4 }

pub @ page_catalog_payload_version ( Vec u ) payload → !i NurlDbErr {
    ? ! ( __page_catalog_magic_ok payload ) {
        ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadMagic } }
    } {}
    : ?u16 version_opt ( bytes_read_u16_be payload 4 )
    ?? version_opt {
        T version → ^ @ !i NurlDbErr { T # i version }
        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

pub @ page_catalog_new i page_size → !PageCatalog NurlDbErr {
    : *PageCatalogState st # *PageCatalogState ( nurl_alloc Z PageCatalogState )
    = . st page_size page_size
    = . st next_db_id 1
    = . st next_txn_id 1
    = . st allocator ( page_alloc_new 0 )
    = . st dbs ( vec_new [PageCatalogDb] )
    ^ @ !PageCatalog NurlDbErr { T @ PageCatalog { # s st } }
}

pub @ page_catalog_free PageCatalog catalog → v {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ( vec_free_with [PageCatalogDb] . st dbs \ PageCatalogDb db → v { ( __page_catalog_db_free db ) } )
    ( page_alloc_free . st allocator )
    ( nurl_free . catalog ctl )
}

pub @ page_catalog_db_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ ( vec_len [PageCatalogDb] . st dbs )
}

pub @ page_catalog_free_page_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ ( page_alloc_free_count . st allocator )
}

pub @ page_catalog_retired_page_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ ( page_alloc_retired_count . st allocator )
}

pub @ page_catalog_record_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ~ i total 0
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogDb] . st dbs ) {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → = total + total ( page_btree_count . db tree )
            F _ → {}
        }
        = k + k 1
    }
    ^ total
}

pub @ page_catalog_page_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ~ i total 0
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogDb] . st dbs ) {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → = total + total ( page_btree_reachable_page_count . db tree )
            F _ → {}
        }
        = k + k 1
    }
    ^ total
}

pub @ page_catalog_dirty_page_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ~ i total 0
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogDb] . st dbs ) {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → = total + total ( page_cache_dirty_count ( page_btree_cache . db tree ) )
            F _ → {}
        }
        = k + k 1
    }
    ^ total
}

pub @ page_catalog_overflow_page_count PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ~ i total 0
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogDb] . st dbs ) {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → = total + total ( page_btree_overflow_page_count . db tree )
            F _ → {}
        }
        = k + k 1
    }
    ^ total
}

pub @ page_catalog_page_size PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ . st page_size
}

pub @ page_catalog_next_page_id PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ ( page_alloc_next_id . st allocator )
}

pub @ page_catalog_next_db_id PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ . st next_db_id
}

pub @ page_catalog_next_txn_id PageCatalog catalog → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ^ . st next_txn_id
}

pub @ page_catalog_set_next_txn_id PageCatalog catalog i wanted_next_txn_id → v {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i current . st next_txn_id
    ? > wanted_next_txn_id current { = . st next_txn_id wanted_next_txn_id } {}
}

@ __page_catalog_find_id PageCatalog catalog i db_id → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i n ( vec_len [PageCatalogDb] . st dbs )
    : ~ i k 0
    ~ < k n {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → { ? == . db db_id db_id { ^ k } {} }
            F _ → {}
        }
        = k + k 1
    }
    ^ -1
}

@ __page_catalog_find_name PageCatalog catalog s name → i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i n ( vec_len [PageCatalogDb] . st dbs )
    : ~ i k 0
    ~ < k n {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → {
                ? != 0 ( nurl_str_eq ( string_data . db name ) name ) { ^ k } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ -1
}

@ __page_catalog_add_tree PageCatalog catalog i db_id s name PageBtree tree → v {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ( vec_push [PageCatalogDb] . st dbs @ PageCatalogDb { db_id ( string_from name ) tree } )
    ? >= db_id . st next_db_id { = . st next_db_id + db_id 1 } {}
}

@ __page_catalog_validate_identity PageCatalog catalog i db_id s name → !v NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i id_idx ( __page_catalog_find_id catalog db_id )
    ? >= id_idx 0 {
        : ?PageCatalogDb got_id ( vec_get [PageCatalogDb] . st dbs id_idx )
        ?? got_id {
            T db → {
                ? != ( nurl_str_eq ( string_data . db name ) name ) 1 {
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                } {}
            }
            F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        }
    } {}
    : i name_idx ( __page_catalog_find_name catalog name )
    ? >= name_idx 0 {
        : ?PageCatalogDb got_name ( vec_get [PageCatalogDb] . st dbs name_idx )
        ?? got_name {
            T db → {
                ? != . db db_id db_id {
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                } {}
            }
            F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ __page_catalog_validate_new_identity PageCatalog catalog i db_id s name → !v NurlDbErr {
    ? >= ( __page_catalog_find_id catalog db_id ) 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    ? >= ( __page_catalog_find_name catalog name ) 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

pub @ page_catalog_db_name PageCatalog catalog i db_id → ?String {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i idx ( __page_catalog_find_id catalog db_id )
    ? < idx 0 { ^ @ ?String { F ( string_new ) } } {}
    : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs idx )
    ?? got {
        T db → ^ @ ?String { T ( string_from ( string_data . db name ) ) }
        F _ → {}
    }
    ^ @ ?String { F ( string_new ) }
}

pub @ page_catalog_database_id PageCatalog catalog s name → ?i {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i idx ( __page_catalog_find_name catalog name )
    ? < idx 0 { ^ @ ?i { F 0 } } {}
    : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs idx )
    ?? got {
        T db → ^ @ ?i { T . db db_id }
        F _ → {}
    }
    ^ @ ?i { F 0 }
}

pub @ page_catalog_ensure_db PageCatalog catalog i db_id s name → !v NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : !v NurlDbErr identity_r ( __page_catalog_validate_identity catalog db_id name )
    ?? identity_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {}
    }
    : i idx ( __page_catalog_find_id catalog db_id )
    ? >= idx 0 {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    : !PageBtree NurlDbErr tree_r ( page_btree_new_with_allocator . st page_size . st allocator )
    ?? tree_r {
        F e → ^ @ !v NurlDbErr { F e }
        T tree → {
            ( __page_catalog_add_tree catalog db_id name tree )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

pub @ page_catalog_create_db PageCatalog catalog s name → !i NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i existing ( __page_catalog_find_name catalog name )
    ? >= existing 0 {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs existing )
        ?? got { T db → ^ @ !i NurlDbErr { T . db db_id } F _ → {} }
    } {}
    : i db_id . st next_db_id
    : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog db_id name )
    ?? ensure_r {
        T _ → ^ @ !i NurlDbErr { T db_id }
        F e → ^ @ !i NurlDbErr { F e }
    }
}

pub @ page_catalog_tree PageCatalog catalog i db_id → ?PageBtree {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i idx ( __page_catalog_find_id catalog db_id )
    ? < idx 0 { ^ @ ?PageBtree { F @ PageBtree { `0` } } } {}
    : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs idx )
    ?? got {
        T db → ^ @ ?PageBtree { T . db tree }
        F _ → {}
    }
    ^ @ ?PageBtree { F @ PageBtree { `0` } }
}

pub @ page_catalog_put PageCatalog catalog i db_id ( Vec u ) key ( Vec u ) value → !v NurlDbErr {
    : ?PageBtree tree_opt ( page_catalog_tree catalog db_id )
    ?? tree_opt {
        T tree → ^ ( page_btree_put tree key value )
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

pub @ page_catalog_delete PageCatalog catalog i db_id ( Vec u ) key → !b NurlDbErr {
    : ?PageBtree tree_opt ( page_catalog_tree catalog db_id )
    ?? tree_opt {
        T tree → ^ ( page_btree_delete tree key )
        F _ → ^ @ !b NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

pub @ page_catalog_get PageCatalog catalog i db_id ( Vec u ) key → ?( Vec u ) {
    : !DbValue NurlDbErr checked ( page_catalog_get_checked catalog db_id key )
    ?? checked {
        F _ → ^ @ ?( Vec u ) { F ( vec_new [u] ) }
        T value → {
            ? . value found {
                ^ @ ?( Vec u ) { T . value value }
            } {
                ^ @ ?( Vec u ) { F . value value }
            }
        }
    }
}

pub @ page_catalog_get_checked PageCatalog catalog i db_id ( Vec u ) key → !DbValue NurlDbErr {
    : ?PageBtree tree_opt ( page_catalog_tree catalog db_id )
    ?? tree_opt {
        T tree → ^ ( page_btree_get_checked tree key )
        F _ → ^ @ !DbValue NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
}

pub @ page_catalog_count PageCatalog catalog i db_id → i {
    : ?PageBtree tree_opt ( page_catalog_tree catalog db_id )
    ?? tree_opt {
        T tree → ^ ( page_btree_count tree )
        F _ → {}
    }
    ^ 0
}

pub @ page_catalog_entries_snapshot PageCatalog catalog → !( Vec PageCatalogKv ) NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ( Vec PageCatalogKv ) out ( vec_new [PageCatalogKv] )
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogDb] . st dbs ) {
        : ?PageCatalogDb db_opt ( vec_get [PageCatalogDb] . st dbs k )
        ?? db_opt {
            T db → {
                : !( Vec PageBtreeEntry ) NurlDbErr entries_r ( page_btree_entries_snapshot . db tree )
                ?? entries_r {
                    F e → {
                        ( page_catalog_entries_free out )
                        ^ @ !( Vec PageCatalogKv ) NurlDbErr { F e }
                    }
                    T entries → {
                        : ~ i j 0
                        ~ < j ( vec_len [PageBtreeEntry] entries ) {
                            : ?PageBtreeEntry entry_opt ( vec_get [PageBtreeEntry] entries j )
                            ?? entry_opt {
                                T entry → {
                                    ( vec_push [PageCatalogKv] out @ PageCatalogKv {
                                        . db db_id
                                        ( string_from ( string_data . db name ) )
                                        ( bytes_clone . entry key )
                                        ( bytes_clone . entry value )
                                    } )
                                }
                                F _ → {}
                            }
                            = j + j 1
                        }
                        ( __page_btree_entries_free entries )
                    }
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !( Vec PageCatalogKv ) NurlDbErr { T out }
}

pub @ page_catalog_verify PageCatalog catalog → !v NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ( Vec i ) seen_pages ( vec_new [i] )
    : i db_count ( vec_len [PageCatalogDb] . st dbs )
    : ~ i k 0
    ~ < k db_count {
        : ?PageCatalogDb db_opt ( vec_get [PageCatalogDb] . st dbs k )
        ?? db_opt {
            T db → {
                : ~ i j + k 1
                ~ < j db_count {
                    : ?PageCatalogDb other_opt ( vec_get [PageCatalogDb] . st dbs j )
                    ?? other_opt {
                        T other → {
                            ? == . db db_id . other db_id {
                                ( vec_free [i] seen_pages )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            } {}
                            ? == ( nurl_str_eq ( string_data . db name ) ( string_data . other name ) ) 1 {
                                ( vec_free [i] seen_pages )
                                ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                            } {}
                        }
                        F _ → {}
                    }
                    = j + j 1
                }
                : !v NurlDbErr ids_r ( page_btree_collect_page_ids . db tree seen_pages )
                ?? ids_r {
                    F e → {
                        ( vec_free [i] seen_pages )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : !v NurlDbErr tree_r ( page_btree_verify . db tree )
                ?? tree_r {
                    F e → {
                        ( vec_free [i] seen_pages )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    : !v NurlDbErr alloc_r ( page_alloc_verify_free_lists . st allocator seen_pages )
    ?? alloc_r {
        F e → {
            ( vec_free [i] seen_pages )
            ^ @ !v NurlDbErr { F e }
        }
        T _ → {}
    }
    ( vec_free [i] seen_pages )
    ^ @ !v NurlDbErr { T 0 }
}

pub @ page_catalog_verify_space_policy PageCatalog catalog → !v NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ~ i k 0
    ~ < k ( vec_len [PageCatalogDb] . st dbs ) {
        : ?PageCatalogDb got ( vec_get [PageCatalogDb] . st dbs k )
        ?? got {
            T db → {
                : !v NurlDbErr policy_r ( page_btree_verify_space_policy . db tree )
                ?? policy_r {
                    F e → ^ @ !v NurlDbErr { F e }
                    T _ → {}
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

pub @ page_catalog_payload PageCatalog catalog → !( Vec u ) NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ( Vec u ) out ( vec_with_cap [u] 256 )
    ( __page_catalog_magic_push out )
    ( bytes_push_u16_be out # u16 ( page_catalog_checkpoint_version ) )
    ( bytes_push_u16_be out # u16 0 )
    ( bytes_push_u64_be out # u64 . st page_size )
    ( bytes_push_u64_be out # u64 . st next_db_id )
    ( bytes_push_u64_be out # u64 . st next_txn_id )
    : i db_count ( vec_len [PageCatalogDb] . st dbs )
    ( bytes_push_u32_be out # u32 db_count )
    : ~ i k 0
    ~ < k db_count {
        : ?PageCatalogDb db_opt ( vec_get [PageCatalogDb] . st dbs k )
        ?? db_opt {
            T db → {
                : ( Vec u ) name_bytes ( bytes_from_str ( string_data . db name ) )
                ( bytes_push_u64_be out # u64 . db db_id )
                ( bytes_push_u64_be out # u64 ( page_btree_root_page_id . db tree ) )
                ( bytes_push_u64_be out # u64 ( page_btree_next_page_id . db tree ) )
                ( bytes_push_u32_be out # u32 ( vec_len [u] name_bytes ) )
                ( vec_extend [u] out name_bytes )
                ( vec_free [u] name_bytes )
                : !( Vec PageBtreeEntry ) NurlDbErr entries_r ( page_btree_entries_snapshot . db tree )
                ?? entries_r {
                    F e → {
                        ( vec_free [u] out )
                        ^ @ !( Vec u ) NurlDbErr { F e }
                    }
                    T entries → {
                        : i entry_count ( vec_len [PageBtreeEntry] entries )
                        ( bytes_push_u32_be out # u32 entry_count )
                        : ~ i j 0
                        ~ < j entry_count {
                            : ?PageBtreeEntry entry_opt ( vec_get [PageBtreeEntry] entries j )
                            ?? entry_opt {
                                T entry → {
                                    ( bytes_push_u32_be out # u32 ( vec_len [u] . entry key ) )
                                    ( vec_extend [u] out . entry key )
                                    ( bytes_push_u32_be out # u32 ( vec_len [u] . entry value ) )
                                    ( vec_extend [u] out . entry value )
                                }
                                F _ → {}
                            }
                            = j + j 1
                        }
                        ( __page_btree_entries_free entries )
                    }
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !( Vec u ) NurlDbErr { T out }
}

pub @ page_catalog_rootmap_payload PageCatalog catalog → !( Vec u ) NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ( Vec u ) out ( vec_with_cap [u] 256 )
    ( __page_catalog_magic_push out )
    ( bytes_push_u16_be out # u16 ( page_catalog_rootmap_freelist_checkpoint_version ) )
    ( bytes_push_u16_be out # u16 0 )
    ( bytes_push_u64_be out # u64 . st page_size )
    ( bytes_push_u64_be out # u64 . st next_db_id )
    ( bytes_push_u64_be out # u64 . st next_txn_id )
    ( bytes_push_u64_be out # u64 ( page_alloc_next_id . st allocator ) )
    : i free_count ( page_alloc_checkpoint_free_count . st allocator )
    ( bytes_push_u32_be out # u32 free_count )
    : ~ i free_idx 0
    ~ < free_idx free_count {
        ( bytes_push_u64_be out # u64 ( page_alloc_checkpoint_free_id_at . st allocator free_idx ) )
        = free_idx + free_idx 1
    }
    : String pf_name ( page_file_name )
    : ( Vec u ) pf_bytes ( bytes_from_str ( string_data pf_name ) )
    ( bytes_push_u32_be out # u32 ( vec_len [u] pf_bytes ) )
    ( vec_extend [u] out pf_bytes )
    ( vec_free [u] pf_bytes )
    ( string_free pf_name )
    : i db_count ( vec_len [PageCatalogDb] . st dbs )
    ( bytes_push_u32_be out # u32 db_count )
    : ~ i k 0
    ~ < k db_count {
        : ?PageCatalogDb db_opt ( vec_get [PageCatalogDb] . st dbs k )
        ?? db_opt {
            T db → {
                : ( Vec u ) name_bytes ( bytes_from_str ( string_data . db name ) )
                ( bytes_push_u64_be out # u64 . db db_id )
                ( bytes_push_u64_be out # u64 ( page_btree_root_page_id . db tree ) )
                ( bytes_push_u64_be out # u64 ( page_btree_next_page_id . db tree ) )
                ( bytes_push_u32_be out # u32 ( vec_len [u] name_bytes ) )
                ( vec_extend [u] out name_bytes )
                ( vec_free [u] name_bytes )
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !( Vec u ) NurlDbErr { T out }
}

pub @ page_catalog_flush_dirty PageCatalog catalog PageFile pf → !i NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : i db_count ( vec_len [PageCatalogDb] . st dbs )
    : ~ i flushed 0
    : ~ i k 0
    ~ < k db_count {
        : ?PageCatalogDb db_opt ( vec_get [PageCatalogDb] . st dbs k )
        ?? db_opt {
            T db → {
                : !i NurlDbErr flush_r ( page_btree_flush_dirty . db tree pf )
                ?? flush_r {
                    T n → = flushed + flushed n
                    F e → ^ @ !i NurlDbErr { F e }
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !i NurlDbErr { T flushed }
}

pub @ page_catalog_load_payload PageCatalog catalog ( Vec u ) payload → !v NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    ? ! ( __page_catalog_magic_ok payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadMagic } }
    } {}
    : ~ i off 4
    : ?u16 version_opt ( bytes_read_u16_be payload off )
    ?? version_opt {
        T version → {
            ? != # i version ( page_catalog_checkpoint_version ) {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbUnsupportedVersion } }
            } {}
        }
        F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    }
    = off + off 4
    : ?u64 page_size_opt ( bytes_read_u64_be payload off )
    ?? page_size_opt { T x → { = . st page_size # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ?u64 next_db_opt ( bytes_read_u64_be payload off )
    ?? next_db_opt { T x → { = . st next_db_id # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ?u64 next_txn_opt ( bytes_read_u64_be payload off )
    ?? next_txn_opt { T x → { = . st next_txn_id # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ?u32 db_count_opt ( bytes_read_u32_be payload off )
    : ~ i db_count 0
    ?? db_count_opt { T x → { = db_count # i x = off + off 4 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }

    ( vec_free_with [PageCatalogDb] . st dbs \ PageCatalogDb db → v { ( __page_catalog_db_free db ) } )
    = . st dbs ( vec_new [PageCatalogDb] )

    : ~ i k 0
    ~ < k db_count {
        : ?u64 db_id_opt ( bytes_read_u64_be payload off )
        : ~ i db_id 0
        ?? db_id_opt { T x → { = db_id # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        : ?u64 root_opt ( bytes_read_u64_be payload off )
        ?? root_opt { T _ → = off + off 8 F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        : ?u64 next_page_opt ( bytes_read_u64_be payload off )
        ?? next_page_opt { T _ → = off + off 8 F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        : ?u32 name_len_opt ( bytes_read_u32_be payload off )
        : ~ i name_len 0
        ?? name_len_opt { T x → { = name_len # i x = off + off 4 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        ? > + off name_len ( vec_len [u] payload ) {
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
        } {}
        : ( Vec u ) name_bytes ( bytes_slice payload off + off name_len )
        : String name ( bytes_to_str name_bytes )
        ( vec_free [u] name_bytes )
        = off + off name_len
        : !v NurlDbErr ensure_r ( page_catalog_ensure_db catalog db_id ( string_data name ) )
        ( string_free name )
        ?? ensure_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
        : ?PageBtree tree_opt ( page_catalog_tree catalog db_id )
        : ~ PageBtree tree @ PageBtree { `0` }
        ?? tree_opt {
            T t → = tree t
            F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
        }
        : ?u32 entry_count_opt ( bytes_read_u32_be payload off )
        : ~ i entry_count 0
        ?? entry_count_opt { T x → { = entry_count # i x = off + off 4 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
        : ~ i j 0
        ~ < j entry_count {
            : ?u32 key_len_opt ( bytes_read_u32_be payload off )
            : ~ i key_len 0
            ?? key_len_opt { T x → { = key_len # i x = off + off 4 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
            ? > + off key_len ( vec_len [u] payload ) {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
            } {}
            : ( Vec u ) key ( bytes_slice payload off + off key_len )
            = off + off key_len
            : ?u32 value_len_opt ( bytes_read_u32_be payload off )
            : ~ i value_len 0
            ?? value_len_opt { T x → { = value_len # i x = off + off 4 } F _ → { ( vec_free [u] key ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
            ? > + off value_len ( vec_len [u] payload ) {
                ( vec_free [u] key )
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
            } {}
            : ( Vec u ) value ( bytes_slice payload off + off value_len )
            = off + off value_len
            : !v NurlDbErr put_r ( page_btree_put tree key value )
            ( vec_free [u] key )
            ( vec_free [u] value )
            ?? put_r { F e → ^ @ !v NurlDbErr { F e } T _ → {} }
            = j + j 1
        }
        = k + k 1
    }
    ? != off ( vec_len [u] payload ) {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

pub @ page_catalog_load_payload_home PageCatalog catalog ( Vec u ) payload s home i checkpoint_lsn → !v NurlDbErr {
    : !i NurlDbErr version_r ( page_catalog_payload_version payload )
    : ~ i checkpoint_version 0
    ?? version_r {
        F e → ^ @ !v NurlDbErr { F e }
        T version → {
            = checkpoint_version version
            ? == version ( page_catalog_checkpoint_version ) {
                ^ ( page_catalog_load_payload catalog payload )
            } {}
            ? & & != version ( page_catalog_rootmap_checkpoint_version ) != version ( page_catalog_rootmap_global_checkpoint_version ) != version ( page_catalog_rootmap_freelist_checkpoint_version ) {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbUnsupportedVersion } }
            } {}
        }
    }

    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : ~ i off 8
    : ?u64 page_size_opt ( bytes_read_u64_be payload off )
    ?? page_size_opt { T x → { = . st page_size # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ?u64 next_db_opt ( bytes_read_u64_be payload off )
    ?? next_db_opt { T x → { = . st next_db_id # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ?u64 next_txn_opt ( bytes_read_u64_be payload off )
    ?? next_txn_opt { T x → { = . st next_txn_id # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    : ~ i global_next_page_id 0
    ? | == checkpoint_version ( page_catalog_rootmap_global_checkpoint_version ) == checkpoint_version ( page_catalog_rootmap_freelist_checkpoint_version ) {
        : ?u64 global_next_opt ( bytes_read_u64_be payload off )
        ?? global_next_opt { T x → { = global_next_page_id # i x = off + off 8 } F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } }
    } {}
    : ( Vec i ) free_ids ( vec_new [i] )
    ? == checkpoint_version ( page_catalog_rootmap_freelist_checkpoint_version ) {
        : ?u32 free_count_opt ( bytes_read_u32_be payload off )
        : ~ i free_count 0
        ?? free_count_opt { T x → { = free_count # i x = off + off 4 } F _ → { ( vec_free [i] free_ids ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
        : ~ i free_idx 0
        ~ < free_idx free_count {
            : ?u64 free_id_opt ( bytes_read_u64_be payload off )
            ?? free_id_opt {
                T x → {
                    ( vec_push [i] free_ids # i x )
                    = off + off 8
                }
                F _ → {
                    ( vec_free [i] free_ids )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                }
            }
            = free_idx + free_idx 1
        }
    } {}
    : ?u32 identity_len_opt ( bytes_read_u32_be payload off )
    : ~ i identity_len 0
    ?? identity_len_opt { T x → { = identity_len # i x = off + off 4 } F _ → { ( vec_free [i] free_ids ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
    ? > + off identity_len ( vec_len [u] payload ) {
        ( vec_free [i] free_ids )
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    : ( Vec u ) identity_bytes ( bytes_slice payload off + off identity_len )
    : String identity ( bytes_to_str identity_bytes )
    : String expected_identity ( page_file_name )
    : b identity_ok ( string_eq identity expected_identity )
    ( vec_free [u] identity_bytes )
    ( string_free identity )
    ( string_free expected_identity )
    ? ! identity_ok {
        ( vec_free [i] free_ids )
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbManifestMismatch } }
    } {}
    = off + off identity_len
    : ?u32 db_count_opt ( bytes_read_u32_be payload off )
    : ~ i db_count 0
    ?? db_count_opt { T x → { = db_count # i x = off + off 4 } F _ → { ( vec_free [i] free_ids ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }

    ( vec_free_with [PageCatalogDb] . st dbs \ PageCatalogDb db → v { ( __page_catalog_db_free db ) } )
    = . st dbs ( vec_new [PageCatalogDb] )

    ? == db_count 0 {
        ? != off ( vec_len [u] payload ) {
            ( vec_free [i] free_ids )
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
        } {}
        ( page_alloc_reset_with_free . st allocator global_next_page_id free_ids )
        ( vec_free [i] free_ids )
        ^ @ !v NurlDbErr { T 0 }
    } {}

    : !PageFile NurlDbErr pf_r ( page_file_open_existing home . st page_size )
    ?? pf_r {
        F e → ^ @ !v NurlDbErr { F e }
        T pf → {
            : ~ i k 0
            ~ < k db_count {
                : ?u64 db_id_opt ( bytes_read_u64_be payload off )
                : ~ i db_id 0
                ?? db_id_opt { T x → { = db_id # i x = off + off 8 } F _ → { : !v NurlDbErr _ ( page_file_close pf ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
                : ?u64 root_opt ( bytes_read_u64_be payload off )
                : ~ i root_page_id 0
                ?? root_opt { T x → { = root_page_id # i x = off + off 8 } F _ → { : !v NurlDbErr _ ( page_file_close pf ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
                : ?u64 next_page_opt ( bytes_read_u64_be payload off )
                : ~ i next_page_id 0
                ?? next_page_opt { T x → { = next_page_id # i x = off + off 8 } F _ → { : !v NurlDbErr _ ( page_file_close pf ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
                ? > next_page_id global_next_page_id {
                    = global_next_page_id next_page_id
                } {}
                : ?u32 name_len_opt ( bytes_read_u32_be payload off )
                : ~ i name_len 0
                ?? name_len_opt { T x → { = name_len # i x = off + off 4 } F _ → { : !v NurlDbErr _ ( page_file_close pf ) ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } }
                ? > + off name_len ( vec_len [u] payload ) {
                    : !v NurlDbErr _ ( page_file_close pf )
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
                } {}
                : ( Vec u ) name_bytes ( bytes_slice payload off + off name_len )
                : String name ( bytes_to_str name_bytes )
                ( vec_free [u] name_bytes )
                = off + off name_len
                : !v NurlDbErr identity_r ( __page_catalog_validate_new_identity catalog db_id ( string_data name ) )
                ?? identity_r {
                    F e → {
                        ( string_free name )
                        : !v NurlDbErr _ ( page_file_close pf )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : ~ PageBtree tree @ PageBtree { `0` }
                : !PageBtree NurlDbErr tree_r ( page_btree_new_loaded_with_allocator . st page_size . st allocator )
                ?? tree_r {
                    F e → {
                        ( string_free name )
                        : !v NurlDbErr _ ( page_file_close pf )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T fresh_tree → {
                        = tree fresh_tree
                        ( __page_catalog_add_tree catalog db_id ( string_data name ) tree )
                    }
                }
                ( string_free name )
                : !v NurlDbErr load_r ( page_btree_load_from_page_file tree pf root_page_id next_page_id checkpoint_lsn )
                ?? load_r {
                    F e → {
                        : !v NurlDbErr _ ( page_file_close pf )
                        ^ @ !v NurlDbErr { F e }
                    }
                    T _ → {}
                }
                = k + k 1
            }
            : !v NurlDbErr close_r ( page_file_close pf )
            ?? close_r {
                F e → {
                    ( vec_free [i] free_ids )
                    ^ @ !v NurlDbErr { F e }
                }
                T _ → {}
            }
            ( page_alloc_reset_with_free . st allocator global_next_page_id free_ids )
            ( vec_free [i] free_ids )
            ? != off ( vec_len [u] payload ) {
                ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
            } {}
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

pub @ page_catalog_checkpoint PageCatalog catalog LogManager log → !i NurlDbErr {
    : !( Vec u ) NurlDbErr payload_r ( page_catalog_payload catalog )
    ?? payload_r {
        F e → ^ @ !i NurlDbErr { F e }
        T payload → {
            : !i NurlDbErr lsn_r ( log_append_record log ( ndb_record_page_checkpoint ) 0 0 payload )
            ( vec_free [u] payload )
            ?? lsn_r {
                F e → ^ @ !i NurlDbErr { F e }
                T lsn → {
                    : !v NurlDbErr sy ( log_checkpoint_sync log )
                    ?? sy {
                        T _ → ^ @ !i NurlDbErr { T lsn }
                        F e → ^ @ !i NurlDbErr { F e }
                    }
                }
            }
        }
    }
}

pub @ page_catalog_checkpoint_home PageCatalog catalog LogManager log s home → !i NurlDbErr {
    : *PageCatalogState st # *PageCatalogState . catalog ctl
    : PageAllocator allocator . st allocator
    : i db_count ( vec_len [PageCatalogDb] . st dbs )
    : !v NurlDbErr verify_r ( page_catalog_verify catalog )
    ?? verify_r {
        F e → ^ @ !i NurlDbErr { F e }
        T _ → {}
    }
    ? > db_count 0 {
        : !PageFile NurlDbErr pf_r ( page_file_open home . st page_size )
        ?? pf_r {
            F e → ^ @ !i NurlDbErr { F e }
            T pf → {
                : !i NurlDbErr flush_r ( page_catalog_flush_dirty catalog pf )
                ?? flush_r {
                    F e → {
                        : !v NurlDbErr _ ( page_file_close pf )
                        ^ @ !i NurlDbErr { F e }
                    }
                    T _ → {}
                }
                : !v NurlDbErr close_r ( page_file_close pf )
                ?? close_r {
                    F e → ^ @ !i NurlDbErr { F e }
                    T _ → {}
                }
            }
        }
    } {}
    : !( Vec u ) NurlDbErr payload_r ( page_catalog_rootmap_payload catalog )
    ?? payload_r {
        F e → ^ @ !i NurlDbErr { F e }
        T payload → {
            : !i NurlDbErr lsn_r ( log_append_record log ( ndb_record_page_checkpoint ) 0 0 payload )
            ( vec_free [u] payload )
            ?? lsn_r {
                F e → ^ @ !i NurlDbErr { F e }
                T lsn → {
                    : !v NurlDbErr sy ( log_checkpoint_sync log )
                    ?? sy {
                        T _ → {
                            ( page_alloc_publish_retired allocator )
                            ^ @ !i NurlDbErr { T lsn }
                        }
                        F e → ^ @ !i NurlDbErr { F e }
                    }
                }
            }
        }
    }
}
