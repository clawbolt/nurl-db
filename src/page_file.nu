// nurl-db/src/page_file.nu — durable fixed-page file helpers for v2.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_format.nu`

: PageFileState {
    String home
    String path
    i page_size
    DurableFile file
}

: PageFile { s ctl }

@ __page_file_io → NurlDbErr {
    ^ @ NurlDbErr { DbIo }
}

@ page_file_name → String {
    ^ ( string_from `pages-v2.ndp` )
}

@ page_file_path s home → String {
    : String name ( page_file_name )
    : String path ( path_join home ( string_data name ) )
    ( string_free name )
    ^ path
}

@ __page_file_offset i page_size i page_id → i {
    ^ * page_size page_id
}

@ page_file_open s home i page_size → !PageFile NurlDbErr {
    ? < page_size ( page_header_len ) {
        ^ @ !PageFile NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    ? ! ( file_exists home ) {
        : !v IoErr cr ( dir_create home )
        ?? cr {
            T _ → {}
            F _ → ^ @ !PageFile NurlDbErr { F ( __page_file_io ) }
        }
    } {}

    : String path ( page_file_path home )
    : ~ b created F
    ? ! ( file_exists ( string_data path ) ) { = created T } {}
    : s mode ? created `w+b` `r+b`
    : !DurableFile IoErr opened ( durable_file_open ( string_data path ) mode )
    ?? opened {
        F _ → {
            ( string_free path )
            ^ @ !PageFile NurlDbErr { F ( __page_file_io ) }
        }
        T file → {
            ? created {
                : !v IoErr sy ( dir_sync home )
                ?? sy {
                    T _ → {}
                    F _ → {
                        : !v IoErr cl ( durable_file_close file )
                        ?? cl { T _ → {} F _ → {} }
                        ( string_free path )
                        ^ @ !PageFile NurlDbErr { F ( __page_file_io ) }
                    }
                }
            } {}
            : *PageFileState st # *PageFileState ( nurl_alloc Z PageFileState )
            = . st home ( string_from home )
            = . st path path
            = . st page_size page_size
            = . st file file
            ^ @ !PageFile NurlDbErr { T @ PageFile { # s st } }
        }
    }
}

@ page_file_open_existing s home i page_size → !PageFile NurlDbErr {
    ? < page_size ( page_header_len ) {
        ^ @ !PageFile NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    : String path ( page_file_path home )
    ? ! ( file_exists ( string_data path ) ) {
        ( string_free path )
        ^ @ !PageFile NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !DurableFile IoErr opened ( durable_file_open ( string_data path ) `r+b` )
    ?? opened {
        F _ → {
            ( string_free path )
            ^ @ !PageFile NurlDbErr { F ( __page_file_io ) }
        }
        T file → {
            : *PageFileState st # *PageFileState ( nurl_alloc Z PageFileState )
            = . st home ( string_from home )
            = . st path path
            = . st page_size page_size
            = . st file file
            ^ @ !PageFile NurlDbErr { T @ PageFile { # s st } }
        }
    }
}

@ page_file_page_size PageFile pf → i {
    : *PageFileState st # *PageFileState . pf ctl
    ^ . st page_size
}

@ page_file_write_page PageFile pf Page p → !v NurlDbErr {
    : *PageFileState st # *PageFileState . pf ctl
    ? < . p page_id 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbPageIdMismatch } }
    } {}
    ? ( fault_should_fail ( fault_page_write ) ) {
        ^ @ !v NurlDbErr { F ( __page_file_io ) }
    } {}
    : !( Vec u ) NurlDbErr encoded_r ( page_encode p . st page_size )
    ?? encoded_r {
        F e → ^ @ !v NurlDbErr { F e }
        T encoded → {
            : i off ( __page_file_offset . st page_size . p page_id )
            : !v IoErr wr ( durable_file_write_at . st file off encoded )
            ( vec_free [u] encoded )
            ?? wr {
                T _ → ^ @ !v NurlDbErr { T 0 }
                F _ → ^ @ !v NurlDbErr { F ( __page_file_io ) }
            }
        }
    }
}

@ page_file_read_page PageFile pf i page_id → !Page NurlDbErr {
    : *PageFileState st # *PageFileState . pf ctl
    ? < page_id 0 {
        ^ @ !Page NurlDbErr { F @ NurlDbErr { DbPageIdMismatch } }
    } {}
    ? ( fault_should_fail ( fault_recovery_read ) ) {
        ^ @ !Page NurlDbErr { F ( __page_file_io ) }
    } {}
    : i off ( __page_file_offset . st page_size page_id )
    : !( Vec u ) IoErr read_r ( durable_file_read_at . st file off . st page_size )
    ?? read_r {
        F _ → ^ @ !Page NurlDbErr { F ( __page_file_io ) }
        T bytes → {
            ? != ( vec_len [u] bytes ) . st page_size {
                ( vec_free [u] bytes )
                ^ @ !Page NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
            } {}
            : !Page NurlDbErr decoded ( page_decode_expected bytes . st page_size page_id )
            ( vec_free [u] bytes )
            ?? decoded {
                T page → ^ @ !Page NurlDbErr { T page }
                F e → ^ @ !Page NurlDbErr { F e }
            }
        }
    }
}

@ page_file_truncate_pages PageFile pf i page_count → !v NurlDbErr {
    : *PageFileState st # *PageFileState . pf ctl
    ? < page_count 0 {
        ^ @ !v NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
    } {}
    : i new_size * page_count . st page_size
    : !v IoErr tr ( durable_file_truncate . st file new_size )
    ?? tr {
        T _ → ^ @ !v NurlDbErr { T 0 }
        F _ → ^ @ !v NurlDbErr { F ( __page_file_io ) }
    }
}

@ page_file_sync PageFile pf → !v NurlDbErr {
    : *PageFileState st # *PageFileState . pf ctl
    ? ( fault_should_fail ( fault_page_sync ) ) {
        ^ @ !v NurlDbErr { F ( __page_file_io ) }
    } {}
    : !v IoErr sy ( durable_file_sync . st file )
    ?? sy {
        T _ → ^ @ !v NurlDbErr { T 0 }
        F _ → ^ @ !v NurlDbErr { F ( __page_file_io ) }
    }
}

@ page_file_close PageFile pf → !v NurlDbErr {
    : *PageFileState st # *PageFileState . pf ctl
    ? ( fault_should_fail ( fault_close ) ) {
        ^ @ !v NurlDbErr { F ( __page_file_io ) }
    } {}
    : !v IoErr sy ( durable_file_sync . st file )
    : ~ b sync_ok T
    ?? sy { T _ → {} F _ → = sync_ok F }
    : !v IoErr cl ( durable_file_close . st file )
    : ~ b close_ok T
    ?? cl { T _ → {} F _ → = close_ok F }
    ( string_free . st home )
    ( string_free . st path )
    ( nurl_free . pf ctl )
    ? & sync_ok close_ok {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    ^ @ !v NurlDbErr { F ( __page_file_io ) }
}
