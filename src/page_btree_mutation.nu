// nurl-db/src/page_btree_mutation.nu — PageV2 mutation helper boundary.
//
// Most COW mutation orchestration still lives in `page_btree.nu` so this
// behavior-preserving refactor does not disturb split propagation semantics.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/page_btree_types.nu`

@ page_btree_mutation_child_count ( Vec PageBtreeChild ) children → i {
    ^ ( vec_len [PageBtreeChild] children )
}
