$ `nurl-db/src/db.nu`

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
    ( nurl_print `alloc-ok\n` )
    ( page_alloc_free pa )
    ^ 0
}
