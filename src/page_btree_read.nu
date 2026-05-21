// nurl-db/src/page_btree_read.nu — PageV2 read-path helpers.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `nurl-db/src/page_btree_types.nu`
$ `nurl-db/src/page_btree_codec.nu`

pub @ __page_btree_child_index_for_key ( Vec PageBtreeChild ) children ( Vec u ) key → i {
    : i n ( vec_len [PageBtreeChild] children )
    ? <= n 1 { ^ 0 } {}
    : ~ i idx 0
    : ~ i k 0
    ~ < k n {
        : ?PageBtreeChild child ( vec_get [PageBtreeChild] children k )
        ?? child {
            T c → {
                ? <= ( __page_bytes_cmp . c first_key key ) 0 {
                    = idx k
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ idx
}
