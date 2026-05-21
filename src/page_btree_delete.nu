// nurl-db/src/page_btree_delete.nu — PageV2 delete/rebalance helper boundary.
//
// Delete collapse, merge, and redistribution remain in `page_btree.nu` until a
// later mechanical extraction can move the mutually recursive COW functions.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/page_btree_types.nu`

@ page_btree_delete_child_count ( Vec PageBtreeChild ) children → i {
    ^ ( vec_len [PageBtreeChild] children )
}
