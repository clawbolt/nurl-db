// nurl-db/src/page_btree_verify.nu — PageV2 verification helpers.

$ `stdlib/core/vec.nu`

pub @ __page_btree_id_seen ( Vec i ) seen i page_id → b {
    : ~ i k 0
    ~ < k ( vec_len [i] seen ) {
        : ?i got ( vec_get [i] seen k )
        ?? got {
            T id → ? == id page_id { ^ T } {}
            F _ → {}
        }
        = k + k 1
    }
    ^ F
}
