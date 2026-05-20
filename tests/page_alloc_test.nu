$ `nurl-db/src/db.nu`
$ `stdlib/core/vec.nu`

@ main → i {
    : PageAllocator pa ( page_alloc_new 7 )
    : i a ( page_alloc_take pa )
    : i b ( page_alloc_take pa )
    ? | != a 7 != b 8 {
        ( nurl_print `bad-initial-allocation\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    ( page_alloc_release pa a )
    ? != ( page_alloc_free_count pa ) 1 {
        ( nurl_print `bad-free-count\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    : i reused ( page_alloc_take pa )
    ? != reused a {
        ( nurl_print `bad-reuse\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    ? != ( page_alloc_next_id pa ) 9 {
        ( nurl_print `bad-next-id\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}

    : i c ( page_alloc_take pa )
    ( page_alloc_retire pa c )
    ? != ( page_alloc_free_count pa ) 0 {
        ( nurl_print `retired-reused-too-early\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    ? != ( page_alloc_retired_count pa ) 1 {
        ( nurl_print `bad-retired-count\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    : i d ( page_alloc_take pa )
    ? == d c {
        ( nurl_print `retired-page-reused-before-publish\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    ( page_alloc_publish_retired pa )
    ? | != ( page_alloc_retired_count pa ) 0 != ( page_alloc_free_count pa ) 1 {
        ( nurl_print `bad-publish-counts\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    : i e ( page_alloc_take pa )
    ? != e c {
        ( nurl_print `retired-page-not-reused-after-publish\n` )
        ( page_alloc_free pa )
        ^ 1
    } {}
    : ( Vec i ) reachable ( vec_new [i] )
    ( vec_push [i] reachable e )
    ( page_alloc_release pa e )
    : !v NurlDbErr verify_overlap ( page_alloc_verify_free_lists pa reachable )
    ?? verify_overlap {
        T _ → {
            ( nurl_print `free-list-overlap-not-detected\n` )
            ( vec_free [i] reachable )
            ( page_alloc_free pa )
            ^ 1
        }
        F _ → {}
    }
    ( vec_free [i] reachable )

    ( nurl_print `alloc-ok\n` )
    ( page_alloc_free pa )
    ^ 0
}
