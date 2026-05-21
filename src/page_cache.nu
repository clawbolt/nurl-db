// nurl-db/src/page_cache.nu — v2 in-process page cache and gate.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`
$ `nurl-db/src/page_file.nu`

: PageCacheEntry {
    Page page
    i pins
    b dirty
    b flushing
}

: PageCacheState {
    ( Vec PageCacheEntry ) entries
    i readers
    b writer_active
}

: PageCache { s ctl }

@ __page_cache_entry_free PageCacheEntry e → v {
    ( page_free . e page )
}

@ page_cache_new → PageCache {
    : *PageCacheState st # *PageCacheState ( nurl_alloc Z PageCacheState )
    = . st entries ( vec_new [PageCacheEntry] )
    = . st readers 0
    = . st writer_active F
    ^ @ PageCache { # s st }
}

@ page_cache_free PageCache cache → v {
    : *PageCacheState st # *PageCacheState . cache ctl
    ( vec_free_with [PageCacheEntry] . st entries \ PageCacheEntry e → v { ( __page_cache_entry_free e ) } )
    ( nurl_free . cache ctl )
}

@ __page_cache_find PageCache cache i page_id → i {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i n ( vec_len [PageCacheEntry] . st entries )
    : ~ i k 0
    ~ < k n {
        : ?PageCacheEntry got ( vec_get [PageCacheEntry] . st entries k )
        ?? got {
            T e → {
                : Page p . e page
                ? == . p page_id page_id { ^ k } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ -1
}

@ __page_cache_replace PageCache cache i idx PageCacheEntry e → v {
    : *PageCacheState st # *PageCacheState . cache ctl
    : ?PageCacheEntry old ( vec_remove [PageCacheEntry] . st entries idx )
    ?? old { T x → ( __page_cache_entry_free x ) F _ → {} }
    : b _ ( vec_insert [PageCacheEntry] . st entries idx e )
}

@ page_cache_len PageCache cache → i {
    : *PageCacheState st # *PageCacheState . cache ctl
    ^ ( vec_len [PageCacheEntry] . st entries )
}

@ page_cache_reader_count PageCache cache → i {
    : *PageCacheState st # *PageCacheState . cache ctl
    ^ . st readers
}

@ page_cache_writer_active PageCache cache → b {
    : *PageCacheState st # *PageCacheState . cache ctl
    ^ . st writer_active
}

@ page_cache_dirty_count PageCache cache → i {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i n ( vec_len [PageCacheEntry] . st entries )
    : ~ i out 0
    : ~ i k 0
    ~ < k n {
        : ?PageCacheEntry got ( vec_get [PageCacheEntry] . st entries k )
        ?? got { T e → ? . e dirty { = out + out 1 } {} F _ → {} }
        = k + k 1
    }
    ^ out
}

@ page_cache_pin_count PageCache cache i page_id → i {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache page_id )
    ? < idx 0 { ^ 0 } {}
    : ?PageCacheEntry got ( vec_get [PageCacheEntry] . st entries idx )
    ?? got { T e → ^ . e pins F _ → {} }
    ^ 0
}

@ page_cache_insert_clean PageCache cache Page p → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache . p page_id )
    : PageCacheEntry e @ PageCacheEntry { ( page_clone p ) 0 F F }
    ? >= idx 0 {
        ( __page_cache_replace cache idx e )
    } {
        ( vec_push [PageCacheEntry] . st entries e )
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ page_cache_insert_dirty PageCache cache Page p → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache . p page_id )
    : PageCacheEntry e @ PageCacheEntry { ( page_clone p ) 0 T F }
    ? >= idx 0 {
        ( __page_cache_replace cache idx e )
    } {
        ( vec_push [PageCacheEntry] . st entries e )
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ page_cache_get_clone PageCache cache i page_id → !Page NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache page_id )
    ? < idx 0 { ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : ?PageCacheEntry got ( vec_get [PageCacheEntry] . st entries idx )
    ?? got {
        T e → ^ @ !Page NurlDbErr { T ( page_clone . e page ) }
        F _ → {}
    }
    ^ @ !Page NurlDbErr { F @ NurlDbErr { DbBadFormat } }
}

@ page_cache_mark_dirty PageCache cache i page_id → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache page_id )
    ? < idx 0 { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : ?PageCacheEntry old ( vec_remove [PageCacheEntry] . st entries idx )
    ?? old {
        T e → {
            = . e dirty T
            : b _ ( vec_insert [PageCacheEntry] . st entries idx e )
            ^ @ !v NurlDbErr { T 0 }
        }
        F _ → {}
    }
    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
}

@ page_cache_pin PageCache cache i page_id → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache page_id )
    ? < idx 0 { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : ?PageCacheEntry old ( vec_remove [PageCacheEntry] . st entries idx )
    ?? old {
        T e → {
            = . e pins + . e pins 1
            : b _ ( vec_insert [PageCacheEntry] . st entries idx e )
            ^ @ !v NurlDbErr { T 0 }
        }
        F _ → {}
    }
    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
}

@ page_cache_unpin PageCache cache i page_id → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : i idx ( __page_cache_find cache page_id )
    ? < idx 0 { ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } } } {}
    : ?PageCacheEntry old ( vec_remove [PageCacheEntry] . st entries idx )
    ?? old {
        T e → {
            ? > . e pins 0 { = . e pins - . e pins 1 } {}
            : b _ ( vec_insert [PageCacheEntry] . st entries idx e )
            ^ @ !v NurlDbErr { T 0 }
        }
        F _ → {}
    }
    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
}

@ page_cache_reader_enter PageCache cache → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    ? . st writer_active {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLockConflict } }
    } {}
    = . st readers + . st readers 1
    ^ @ !v NurlDbErr { T 0 }
}

@ page_cache_reader_enter_snapshot PageCache cache → !v NurlDbErr {
    ^ ( page_cache_reader_enter cache )
}

@ page_cache_reader_exit PageCache cache → v {
    : *PageCacheState st # *PageCacheState . cache ctl
    ? > . st readers 0 { = . st readers - . st readers 1 } {}
}

@ page_cache_reader_exit_snapshot PageCache cache → v {
    ( page_cache_reader_exit cache )
}

@ page_cache_writer_enter PageCache cache → !v NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    ? | . st writer_active > . st readers 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLockConflict } }
    } {}
    = . st writer_active T
    ^ @ !v NurlDbErr { T 0 }
}

@ page_cache_writer_enter_exclusive PageCache cache → !v NurlDbErr {
    ^ ( page_cache_writer_enter cache )
}

@ page_cache_writer_exit PageCache cache → v {
    : *PageCacheState st # *PageCacheState . cache ctl
    = . st writer_active F
}

@ page_cache_writer_exit_exclusive PageCache cache → v {
    ( page_cache_writer_exit cache )
}

@ __page_cache_clear_dirty PageCache cache → v {
    : *PageCacheState st # *PageCacheState . cache ctl
    : ~ i k 0
    ~ < k ( vec_len [PageCacheEntry] . st entries ) {
        : ?PageCacheEntry old ( vec_remove [PageCacheEntry] . st entries k )
        ?? old {
            T e → {
                ? . e dirty {
                    = . e dirty F
                    = . e flushing F
                } {}
                : b _ ( vec_insert [PageCacheEntry] . st entries k e )
            }
            F _ → {}
        }
        = k + k 1
    }
}

@ __page_cache_set_flushing PageCache cache i idx b flushing → v {
    : *PageCacheState st # *PageCacheState . cache ctl
    : ?PageCacheEntry old ( vec_remove [PageCacheEntry] . st entries idx )
    ?? old {
        T e → {
            = . e flushing flushing
            : b _ ( vec_insert [PageCacheEntry] . st entries idx e )
        }
        F _ → {}
    }
}

@ page_cache_flush_dirty PageCache cache PageFile pf → !i NurlDbErr {
    : *PageCacheState st # *PageCacheState . cache ctl
    : ~ i flushed 0
    : ~ i k 0
    ~ < k ( vec_len [PageCacheEntry] . st entries ) {
        : ?PageCacheEntry got ( vec_get [PageCacheEntry] . st entries k )
        ?? got {
            T e → {
                ? . e dirty {
                    ? > . e pins 0 {
                        ^ @ !i NurlDbErr { F @ NurlDbErr { DbLockConflict } }
                    } {}
                    ( __page_cache_set_flushing cache k T )
                    : !v NurlDbErr wr ( page_file_write_page pf . e page )
                    ?? wr {
                        F err → {
                            ( __page_cache_set_flushing cache k F )
                            ^ @ !i NurlDbErr { F err }
                        }
                        T _ → {
                            ( __page_cache_set_flushing cache k F )
                            = flushed + flushed 1
                        }
                    }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    : !v NurlDbErr sy ( page_file_sync pf )
    ?? sy {
        F err → ^ @ !i NurlDbErr { F err }
        T _ → {
            ( __page_cache_clear_dirty cache )
            ^ @ !i NurlDbErr { T flushed }
        }
    }
}
