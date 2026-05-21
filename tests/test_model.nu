// nurl-db/tests/test_model.nu - small reusable model/check helpers.

$ `nurl-db/src/db.nu`

@ test_model_cursor_count Cursor cur → i {
    : ~ i count 0
    : ~ b ok ( cursor_first cur )
    ~ ok {
        = count + count 1
        = ok ( cursor_next cur )
    }
    ^ count
}
