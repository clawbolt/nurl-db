// nurl-db/src/read_result.nu — checked read result values.

$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`

pub : DbValue {
    b found
    ( Vec u ) value
}

pub @ db_value_found ( Vec u ) value → DbValue {
    ^ @ DbValue { T ( bytes_clone value ) }
}

pub @ db_value_missing → DbValue {
    ^ @ DbValue { F ( vec_new [u] ) }
}

pub @ db_value_free DbValue value → v {
    ( vec_free [u] . value value )
}
