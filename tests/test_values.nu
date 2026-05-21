// nurl-db/tests/test_values.nu - shared deterministic test data helpers.

$ `nurl-db/src/db.nu`

@ test_int_key i n → ( Vec u ) {
    ^ ( ndb_bind_int n )
}

@ test_int_value i n → ( Vec u ) {
    ^ ( ndb_bind_int + n 1000 )
}
