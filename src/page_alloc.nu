// nurl-db/src/page_alloc.nu — tiny page-id allocator for PageV2.

$ `stdlib/core/vec.nu`

: PageAllocatorState {
    i next_page_id
    ( Vec i ) free_ids
}

: PageAllocator { s ctl }

@ page_alloc_new i next_page_id → PageAllocator {
    : *PageAllocatorState st # *PageAllocatorState ( nurl_alloc Z PageAllocatorState )
    = . st next_page_id next_page_id
    = . st free_ids ( vec_new [i] )
    ^ @ PageAllocator { # s st }
}

@ page_alloc_free PageAllocator pa → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ( vec_free [i] . st free_ids )
    ( nurl_free . pa ctl )
}

@ page_alloc_next_id PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ^ . st next_page_id
}

@ page_alloc_free_count PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ^ ( vec_len [i] . st free_ids )
}

@ page_alloc_take PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    : ?i reuse ( vec_pop [i] . st free_ids )
    ?? reuse {
        T page_id → ^ page_id
        F _ → {}
    }
    : i page_id . st next_page_id
    = . st next_page_id + . st next_page_id 1
    ^ page_id
}

@ page_alloc_release PageAllocator pa i page_id → v {
    ? > page_id 0 {
        : *PageAllocatorState st # *PageAllocatorState . pa ctl
        : i n ( vec_len [i] . st free_ids )
        : ~ b exists F
        : ~ i k 0
        ~ < k n {
            : ?i got ( vec_get [i] . st free_ids k )
            ?? got { T existing → ? == existing page_id { = exists T } {} F _ → {} }
            = k + k 1
        }
        ? ! exists { ( vec_push [i] . st free_ids page_id ) } {}
    } {}
}

@ page_alloc_reset PageAllocator pa i next_page_id → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    = . st next_page_id next_page_id
    ( vec_clear [i] . st free_ids )
}

@ page_alloc_ensure_next PageAllocator pa i wanted_next_page_id → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ? > wanted_next_page_id . st next_page_id {
        = . st next_page_id wanted_next_page_id
    } {}
}
