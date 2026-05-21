// nurl-db/src/page_alloc.nu — tiny page-id allocator for PageV2.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`

: PageAllocatorState {
    i next_page_id
    ( Vec i ) free_ids
    ( Vec i ) retired_ids
}

: PageAllocator { s ctl }

@ page_alloc_new i next_page_id → PageAllocator {
    : *PageAllocatorState st # *PageAllocatorState ( nurl_alloc Z PageAllocatorState )
    = . st next_page_id next_page_id
    = . st free_ids ( vec_new [i] )
    = . st retired_ids ( vec_new [i] )
    ^ @ PageAllocator { # s st }
}

@ page_alloc_free PageAllocator pa → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ( vec_free [i] . st free_ids )
    ( vec_free [i] . st retired_ids )
    ( nurl_free . pa ctl )
}

@ __page_alloc_contains ( Vec i ) ids i page_id → b {
    : ~ i k 0
    ~ < k ( vec_len [i] ids ) {
        : ?i got ( vec_get [i] ids k )
        ?? got { T existing → ? == existing page_id { ^ T } {} F _ → {} }
        = k + k 1
    }
    ^ F
}

@ __page_alloc_push_unique ( Vec i ) ids i page_id → v {
    ? > page_id 0 {
        ? ! ( __page_alloc_contains ids page_id ) {
            ( vec_push [i] ids page_id )
        } {}
    } {}
}

@ page_alloc_next_id PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ^ . st next_page_id
}

@ page_alloc_free_count PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ^ ( vec_len [i] . st free_ids )
}

@ page_alloc_retired_count PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ^ ( vec_len [i] . st retired_ids )
}

@ page_alloc_checkpoint_free_count PageAllocator pa → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ^ + ( vec_len [i] . st free_ids ) ( vec_len [i] . st retired_ids )
}

@ page_alloc_checkpoint_free_id_at PageAllocator pa i idx → i {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    : i free_n ( vec_len [i] . st free_ids )
    ? < idx free_n {
        : ?i got ( vec_get [i] . st free_ids idx )
        ?? got { T page_id → ^ page_id F _ → {} }
        ^ 0
    } {}
    : i retired_idx - idx free_n
    : ?i retired ( vec_get [i] . st retired_ids retired_idx )
    ?? retired { T page_id → ^ page_id F _ → {} }
    ^ 0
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
        ( __page_alloc_push_unique . st free_ids page_id )
    } {}
}

@ page_alloc_retire PageAllocator pa i page_id → v {
    ? > page_id 0 {
        : *PageAllocatorState st # *PageAllocatorState . pa ctl
        ? ! ( __page_alloc_contains . st free_ids page_id ) {
            ( __page_alloc_push_unique . st retired_ids page_id )
        } {}
    } {}
}

@ page_alloc_publish_retired PageAllocator pa → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    : ~ i k 0
    ~ < k ( vec_len [i] . st retired_ids ) {
        : ?i got ( vec_get [i] . st retired_ids k )
        ?? got {
            T page_id → ( __page_alloc_push_unique . st free_ids page_id )
            F _ → {}
        }
        = k + k 1
    }
    ( vec_clear [i] . st retired_ids )
}

@ page_alloc_reset PageAllocator pa i next_page_id → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    = . st next_page_id next_page_id
    ( vec_clear [i] . st free_ids )
    ( vec_clear [i] . st retired_ids )
}

@ page_alloc_reset_with_free PageAllocator pa i next_page_id ( Vec i ) free_ids → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    = . st next_page_id next_page_id
    ( vec_clear [i] . st free_ids )
    ( vec_clear [i] . st retired_ids )
    : ~ i k 0
    ~ < k ( vec_len [i] free_ids ) {
        : ?i got ( vec_get [i] free_ids k )
        ?? got {
            T page_id → ( __page_alloc_push_unique . st free_ids page_id )
            F _ → {}
        }
        = k + k 1
    }
}

@ page_alloc_ensure_next PageAllocator pa i wanted_next_page_id → v {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    ? > wanted_next_page_id . st next_page_id {
        = . st next_page_id wanted_next_page_id
    } {}
}

@ __page_alloc_verify_one_list PageAllocator pa ( Vec i ) list ( Vec i ) seen ( Vec i ) reachable → !v NurlDbErr {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    : ~ i k 0
    ~ < k ( vec_len [i] list ) {
        : ?i got ( vec_get [i] list k )
        ?? got {
            T page_id → {
                ? | <= page_id 0 >= page_id . st next_page_id {
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                } {}
                ? | ( __page_alloc_contains seen page_id ) ( __page_alloc_contains reachable page_id ) {
                    ^ @ !v NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                } {}
                ( vec_push [i] seen page_id )
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !v NurlDbErr { T 0 }
}

@ page_alloc_verify_free_lists PageAllocator pa ( Vec i ) reachable → !v NurlDbErr {
    : *PageAllocatorState st # *PageAllocatorState . pa ctl
    : ( Vec i ) seen ( vec_new [i] )
    : !v NurlDbErr free_r ( __page_alloc_verify_one_list pa . st free_ids seen reachable )
    ?? free_r {
        F e → {
            ( vec_free [i] seen )
            ^ @ !v NurlDbErr { F e }
        }
        T _ → {}
    }
    : !v NurlDbErr retired_r ( __page_alloc_verify_one_list pa . st retired_ids seen reachable )
    ( vec_free [i] seen )
    ?? retired_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → ^ @ !v NurlDbErr { T 0 }
    }
}
