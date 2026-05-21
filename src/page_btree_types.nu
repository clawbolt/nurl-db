// nurl-db/src/page_btree_types.nu — shared PageV2 B+tree data types.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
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

pub : PageBtreeState {
    PageCache cache
    PageAllocator allocator
    b owns_allocator
    i root_page_id
    i next_page_id
    i page_size
}

pub : PageBtree { s ctl }

pub : PageBtreeCowResult {
    b found
    i page_id
    ( Vec u ) first_key
}

pub : PageBtreeInsertResult {
    b applied
    ( Vec PageBtreeChild ) children
}

pub : PageBtreeDeleteResult {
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

pub @ __page_bytes_cmp ( Vec u ) a ( Vec u ) b → i {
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

pub @ __page_btree_child_free PageBtreeChild c → v {
    ( vec_free [u] . c first_key )
}

pub @ __page_btree_entry_clone PageBtreeEntry e → PageBtreeEntry {
    ^ @ PageBtreeEntry { ( __page_bytes_clone . e key ) ( __page_bytes_clone . e value ) }
}

pub @ __page_btree_entries_free ( Vec PageBtreeEntry ) entries → v {
    ( vec_free_with [PageBtreeEntry] entries \ PageBtreeEntry e → v { ( page_btree_entry_free e ) } )
}

pub @ __page_btree_children_free ( Vec PageBtreeChild ) children → v {
    ( vec_free_with [PageBtreeChild] children \ PageBtreeChild c → v { ( __page_btree_child_free c ) } )
}

pub @ __page_btree_cow_result_free PageBtreeCowResult r → v {
    ( vec_free [u] . r first_key )
}

pub @ __page_btree_cow_not_found → PageBtreeCowResult {
    ^ @ PageBtreeCowResult { F 0 ( vec_new [u] ) }
}

pub @ __page_btree_insert_result_free PageBtreeInsertResult r → v {
    ( __page_btree_children_free . r children )
}

pub @ __page_btree_insert_result_none → PageBtreeInsertResult {
    ^ @ PageBtreeInsertResult { F ( vec_new [PageBtreeChild] ) }
}

pub @ __page_btree_delete_result_free PageBtreeDeleteResult r → v {
    ( vec_free [u] . r first_key )
    ( vec_free [i] . r retired_ids )
}

pub @ __page_btree_delete_not_found → PageBtreeDeleteResult {
    ^ @ PageBtreeDeleteResult { F F 0 ( vec_new [u] ) ( vec_new [i] ) }
}

pub @ __page_btree_delete_pruned ( Vec i ) retired_ids → PageBtreeDeleteResult {
    ^ @ PageBtreeDeleteResult { T T 0 ( vec_new [u] ) retired_ids }
}

pub @ __page_btree_page_ids_single i page_id → ( Vec i ) {
    : ( Vec i ) ids ( vec_new [i] )
    ? > page_id 0 { ( vec_push [i] ids page_id ) } {}
    ^ ids
}

pub @ __page_btree_page_ids_append ( Vec i ) dst ( Vec i ) src → v {
    : ~ i k 0
    ~ < k ( vec_len [i] src ) {
        : ?i got ( vec_get [i] src k )
        ?? got { T page_id → ( vec_push [i] dst page_id ) F _ → {} }
        = k + k 1
    }
}
