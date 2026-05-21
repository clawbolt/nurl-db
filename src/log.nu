// nurl-db/src/log.nu — append-only .ndb log manager.

$ `stdlib/core/string.nu`
$ `stdlib/core/vec.nu`
$ `stdlib/std/bytes.nu`
$ `stdlib/std/cmp.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `stdlib/std/sort.nu`
$ `nurl-db/src/config.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/format.nu`

: LogState {
    String home
    i current_file
    i current_offset
    i next_lsn
    i log_file_max
    DurabilityPolicy durability
    DurableFile file
    b closed
}

: LogManager { s ctl }

: LogScanResult {
    ( Vec NdbRecord ) records
    ( Vec i ) record_files
    ( Vec i ) record_lengths
    ( Vec i ) file_ids
    ( Vec i ) file_sizes
    i max_lsn
    i file_count
    i partial_tail
    i valid_offset
    i highest_file_id
}

@ __db_io → NurlDbErr {
    ^ @ NurlDbErr { DbIo }
}

@ __hex_digit i n → i {
    ? < n 10 { ^ + 48 n } {}
    ^ + 87 n
}

@ __hex_value i c → i {
    ? & >= c 48 <= c 57 { ^ - c 48 } {}
    ? & >= c 97 <= c 102 { ^ + 10 - c 97 } {}
    ? & >= c 65 <= c 70 { ^ + 10 - c 65 } {}
    ^ -1
}

@ log_file_name i file_id → String {
    : String out ( string_with_cap 12 )
    : ~ i shift 28
    ~ >= shift 0 {
        : i d & >> file_id shift 15
        ( string_push_char out ( __hex_digit d ) )
        = shift - shift 4
    }
    ( string_push_str out `.ndb` )
    ^ out
}

@ log_file_path s home i file_id → String {
    : String name ( log_file_name file_id )
    : String path ( path_join home ( string_data name ) )
    ( string_free name )
    ^ path
}

@ __is_ndb_name String name → b {
    ? != ( string_len name ) 12 { ^ F } {}
    ? != ( string_get name 8 ) 46 { ^ F } {}
    ? != ( string_get name 9 ) 110 { ^ F } {}
    ? != ( string_get name 10 ) 100 { ^ F } {}
    ? != ( string_get name 11 ) 98 { ^ F } {}
    ^ T
}

@ log_file_id_from_name String name → ?i {
    ? ! ( __is_ndb_name name ) { ^ @ ?i { F 0 } } {}
    : ~ i out 0
    : ~ i k 0
    ~ < k 8 {
        : i d ( __hex_value ( string_get name k ) )
        ? < d 0 { ^ @ ?i { F 0 } } {}
        = out + * out 16 d
        = k + k 1
    }
    ^ @ ?i { T out }
}

@ __open_file s home i file_id → !DurableFile NurlDbErr {
    : String path ( log_file_path home file_id )
    : s mode ? ( file_exists ( string_data path ) ) `r+b` `w+b`
    : !DurableFile IoErr opened ( durable_file_open ( string_data path ) mode )
    ( string_free path )
    ?? opened {
        T f → ^ @ !DurableFile NurlDbErr { T f }
        F _ → ^ @ !DurableFile NurlDbErr { F ( __db_io ) }
    }
}

@ __scan_bytes ( Vec u ) data → !LogScanResult NurlDbErr {
    : ( Vec NdbRecord ) records ( vec_new [NdbRecord] )
    : ( Vec i ) record_lengths ( vec_new [i] )
    : i n ( vec_len [u] data )
    : ~ i off 0
    : ~ i max_lsn 0
    : ~ i partial_tail 0
    : ~ b going T
    ~ going {
        ? >= off n {
            = going F
        } {
            ? < - n off ( ndb_header_len ) {
                ? < off n { = partial_tail 1 } {}
                = going F
            } {
                : ?u32 payload_len_opt ( bytes_read_u32_be data + off 32 )
                : ~ i payload_len 0
                ?? payload_len_opt {
                    T x → = payload_len # i x
                    F _ → {
                        ( vec_free_with [NdbRecord] records \ NdbRecord r → v { ( ndb_record_free r ) } )
                        ( vec_free [i] record_lengths )
                        ^ @ !LogScanResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    }
                }
                : i total + ( ndb_header_len ) payload_len
                ? > + off total n {
                    = partial_tail 1
                    = going F
                } {
                    : ( Vec u ) rec_bytes ( bytes_slice data off + off total )
                    : !NdbRecord NurlDbErr decoded ( format_decode_record rec_bytes )
                    ( vec_free [u] rec_bytes )
                    ?? decoded {
                        T rec → {
                            ? > . rec lsn max_lsn { = max_lsn . rec lsn } {}
                            ( vec_push [NdbRecord] records rec )
                            ( vec_push [i] record_lengths total )
                            = off + off total
                        }
                        F e → {
                            ( vec_free_with [NdbRecord] records \ NdbRecord r → v { ( ndb_record_free r ) } )
                            ( vec_free [i] record_lengths )
                            ^ @ !LogScanResult NurlDbErr { F e }
                        }
                    }
                }
            }
        }
    }
    ^ @ !LogScanResult NurlDbErr { T @ LogScanResult {
        records
        ( vec_new [i] )
        record_lengths
        ( vec_new [i] )
        ( vec_new [i] )
        max_lsn
        0
        partial_tail
        off
        0
    } }
}

@ __log_scan_result_free_shallow LogScanResult r → v {
    ( vec_free [NdbRecord] . r records )
    ( vec_free [i] . r record_files )
    ( vec_free [i] . r record_lengths )
    ( vec_free [i] . r file_ids )
    ( vec_free [i] . r file_sizes )
}

@ __log_scan_accum_free ( Vec NdbRecord ) records ( Vec i ) record_files ( Vec i ) record_lengths ( Vec i ) file_ids ( Vec i ) file_sizes → v {
    ( vec_free_with [NdbRecord] records \ NdbRecord r → v { ( ndb_record_free r ) } )
    ( vec_free [i] record_files )
    ( vec_free [i] record_lengths )
    ( vec_free [i] file_ids )
    ( vec_free [i] file_sizes )
}

@ __collect_log_files s home → !( Vec String ) NurlDbErr {
    : !( Vec String ) IoErr entries_r ( dir_list home )
    ?? entries_r {
        F _ → ^ @ !( Vec String ) NurlDbErr { F ( __db_io ) }
        T entries → {
            : ( Vec String ) files ( vec_new [String] )
            : i n ( vec_len [String] entries )
            : ~ i k 0
            ~ < k n {
                : ?String got ( vec_get [String] entries k )
                ?? got {
                    T entry → {
                        ? ( __is_ndb_name entry ) {
                            ( vec_push [String] files entry )
                        } {
                            ( string_free entry )
                        }
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free [String] entries )
            ( sort_by [String] files \ String a String b → i { ^ ( cmp_string a b ) } )
            ^ @ !( Vec String ) NurlDbErr { T files }
        }
    }
}

@ log_scan_home s home → !LogScanResult NurlDbErr {
    : !( Vec String ) NurlDbErr files_r ( __collect_log_files home )
    ?? files_r {
        F e → ^ @ !LogScanResult NurlDbErr { F e }
        T files → {
            : ( Vec NdbRecord ) all ( vec_new [NdbRecord] )
            : ( Vec i ) all_record_files ( vec_new [i] )
            : ( Vec i ) all_record_lengths ( vec_new [i] )
            : ( Vec i ) file_ids ( vec_new [i] )
            : ( Vec i ) file_sizes ( vec_new [i] )
            : ~ i max_lsn 0
            : ~ i partial_tail 0
            : ~ i valid_offset 0
            : ~ i highest_file_id 0
            : i count ( vec_len [String] files )
            : ~ i k 0
            ~ < k count {
                : ?String name_opt ( vec_get [String] files k )
                ?? name_opt {
                    T name → {
                        : ~ i file_id 0
                        : ?i file_id_opt ( log_file_id_from_name name )
                        ?? file_id_opt {
                            T fid → {
                                = file_id fid
                                ? > fid highest_file_id { = highest_file_id fid } {}
                            }
                            F _ → {}
                        }
                        : String path ( path_join home ( string_data name ) )
                        : !( Vec u ) IoErr bytes_r ( read_file_bytes ( string_data path ) )
                        ( string_free path )
                        ?? bytes_r {
                            F _ → {
                                ( vec_free_with [String] files \ String s → v { ( string_free s ) } )
                                ( __log_scan_accum_free all all_record_files all_record_lengths file_ids file_sizes )
                                ^ @ !LogScanResult NurlDbErr { F ( __db_io ) }
                            }
                            T bytes → {
                                : i file_size ( vec_len [u] bytes )
                                : !LogScanResult NurlDbErr one_r ( __scan_bytes bytes )
                                ( vec_free [u] bytes )
                                ?? one_r {
                                    F e → {
                                        ( vec_free_with [String] files \ String s → v { ( string_free s ) } )
                                        ( __log_scan_accum_free all all_record_files all_record_lengths file_ids file_sizes )
                                        ^ @ !LogScanResult NurlDbErr { F e }
                                    }
                                    T one → {
                                        ( vec_push [i] file_ids file_id )
                                        ( vec_push [i] file_sizes file_size )
                                        ? == . one partial_tail 1 {
                                            ? < k - count 1 {
                                                ( log_scan_result_free one )
                                                ( vec_free_with [String] files \ String s → v { ( string_free s ) } )
                                                ( __log_scan_accum_free all all_record_files all_record_lengths file_ids file_sizes )
                                                ^ @ !LogScanResult NurlDbErr { F @ NurlDbErr { DbLengthMismatch } }
                                            } {
                                                = partial_tail 1
                                            }
                                        } {}
                                        ? == k - count 1 { = valid_offset . one valid_offset } {}
                                        ? > . one max_lsn max_lsn { = max_lsn . one max_lsn } {}
                                        : i nr ( vec_len [NdbRecord] . one records )
                                        : ~ i j 0
                                        ~ < j nr {
                                            : ?NdbRecord ro ( vec_get [NdbRecord] . one records j )
                                            ?? ro {
                                                T rec → {
                                                    : ?i len_opt ( vec_get [i] . one record_lengths j )
                                                    ?? len_opt {
                                                        T record_len → {
                                                            ( vec_push [NdbRecord] all rec )
                                                            ( vec_push [i] all_record_files file_id )
                                                            ( vec_push [i] all_record_lengths record_len )
                                                        }
                                                        F _ → {
                                                            ( log_scan_result_free one )
                                                            ( vec_free_with [String] files \ String s → v { ( string_free s ) } )
                                                            ( __log_scan_accum_free all all_record_files all_record_lengths file_ids file_sizes )
                                                            ^ @ !LogScanResult NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                                                        }
                                                    }
                                                }
                                                F _ → {}
                                            }
                                            = j + j 1
                                        }
                                        ( __log_scan_result_free_shallow one )
                                    }
                                }
                            }
                        }
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free_with [String] files \ String s → v { ( string_free s ) } )
            ^ @ !LogScanResult NurlDbErr { T @ LogScanResult {
                all
                all_record_files
                all_record_lengths
                file_ids
                file_sizes
                max_lsn
                count
                partial_tail
                valid_offset
                highest_file_id
            } }
        }
    }
}

@ log_list_file_ids s home → !( Vec i ) NurlDbErr {
    : !( Vec String ) NurlDbErr files_r ( __collect_log_files home )
    ?? files_r {
        F e → ^ @ !( Vec i ) NurlDbErr { F e }
        T files → {
            : ( Vec i ) ids ( vec_new [i] )
            : i n ( vec_len [String] files )
            : ~ i k 0
            ~ < k n {
                : ?String got ( vec_get [String] files k )
                ?? got {
                    T name → {
                        : ?i id_opt ( log_file_id_from_name name )
                        ?? id_opt {
                            T id → ( vec_push [i] ids id )
                            F _ → {}
                        }
                        ( string_free name )
                    }
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free [String] files )
            ( sort_by [i] ids \ i a i b → i { ^ ( cmp_int a b ) } )
            ^ @ !( Vec i ) NurlDbErr { T ids }
        }
    }
}

@ log_file_size s home i file_id → !i NurlDbErr {
    : String path ( log_file_path home file_id )
    : !i IoErr size_r ( file_size ( string_data path ) )
    ( string_free path )
    ?? size_r {
        T n → ^ @ !i NurlDbErr { T n }
        F _ → ^ @ !i NurlDbErr { F ( __db_io ) }
    }
}

@ log_delete_file s home i file_id → !v NurlDbErr {
    : String path ( log_file_path home file_id )
    ? ( file_exists ( string_data path ) ) {
        : !v IoErr del_r ( file_delete ( string_data path ) )
        ( string_free path )
        ?? del_r {
            T _ → ^ @ !v NurlDbErr { T 0 }
            F _ → ^ @ !v NurlDbErr { F ( __db_io ) }
        }
    } {
        ( string_free path )
        ^ @ !v NurlDbErr { T 0 }
    }
}

@ log_record_file_for_lsn s home i target_lsn → !i NurlDbErr {
    : !LogScanResult NurlDbErr scan_r ( log_scan_home home )
    ?? scan_r {
        F e → ^ @ !i NurlDbErr { F e }
        T scan → {
            : !i NurlDbErr file_r ( log_scan_record_file_for_lsn scan target_lsn )
            ( log_scan_result_free scan )
            ^ file_r
        }
    }
}

@ log_scan_record_file_for_lsn LogScanResult scan i target_lsn → !i NurlDbErr {
    : i n ( vec_len [NdbRecord] . scan records )
    : ~ i k 0
    ~ < k n {
        : ?NdbRecord got ( vec_get [NdbRecord] . scan records k )
        ?? got {
            T rec → {
                ? == . rec lsn target_lsn {
                    : ?i file_opt ( vec_get [i] . scan record_files k )
                    ?? file_opt {
                        T file_id → ^ @ !i NurlDbErr { T file_id }
                        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
                    }
                } {}
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !i NurlDbErr { F @ NurlDbErr { DbBadFormat } }
}

@ log_scan_result_free LogScanResult r → v {
    ( vec_free_with [NdbRecord] . r records \ NdbRecord rec → v { ( ndb_record_free rec ) } )
    ( vec_free [i] . r record_files )
    ( vec_free [i] . r record_lengths )
    ( vec_free [i] . r file_ids )
    ( vec_free [i] . r file_sizes )
}

@ log_open EnvConfig cfg → !LogManager NurlDbErr {
    ? ! ( file_exists ( string_data . cfg home ) ) {
        : !v IoErr cr ( dir_create ( string_data . cfg home ) )
        ?? cr {
            T _ → {}
            F _ → ^ @ !LogManager NurlDbErr { F ( __db_io ) }
        }
    } {}
    : !LogScanResult NurlDbErr scan_r ( log_scan_home ( string_data . cfg home ) )
    ?? scan_r {
        F e → ^ @ !LogManager NurlDbErr { F e }
        T scan → {
            : ~ i file_id 0
            ? > . scan file_count 0 { = file_id . scan highest_file_id } {}
            : i offset . scan valid_offset
            : !DurableFile NurlDbErr file_r ( __open_file ( string_data . cfg home ) file_id )
            ?? file_r {
                F e → {
                    ( log_scan_result_free scan )
                    ^ @ !LogManager NurlDbErr { F e }
                }
                T file → {
                    ? == . scan partial_tail 1 {
                        ? ( fault_should_fail ( fault_tail_truncate ) ) {
                            ( durable_file_close file )
                            ( log_scan_result_free scan )
                            ^ @ !LogManager NurlDbErr { F ( __db_io ) }
                        } {}
                        : !v IoErr trunc_r ( durable_file_truncate file offset )
                        ?? trunc_r {
                            T _ → {}
                            F _ → {
                                ( durable_file_close file )
                                ( log_scan_result_free scan )
                                ^ @ !LogManager NurlDbErr { F ( __db_io ) }
                            }
                        }
                    } {}
                    : *LogState st # *LogState ( nurl_alloc Z LogState )
                    = . st home ( string_from ( string_data . cfg home ) )
                    = . st current_file file_id
                    = . st current_offset offset
                    = . st next_lsn + . scan max_lsn 1
                    = . st log_file_max . cfg log_file_max
                    = . st durability . cfg durability
                    = . st file file
                    = . st closed F
                    ( log_scan_result_free scan )
                    ^ @ !LogManager NurlDbErr { T @ LogManager { # s st } }
                }
            }
        }
    }
}

@ log_close_keep_state LogManager lm → !v NurlDbErr {
    : *LogState st # *LogState . lm ctl
    ? . st closed {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    ? ( fault_should_fail ( fault_close ) ) {
        ^ @ !v NurlDbErr { F ( __db_io ) }
    } {}
    : !v IoErr sync_r ( durable_file_sync . st file )
    ?? sync_r { T _ → {} F _ → {} }
    : !v IoErr close_r ( durable_file_close . st file )
    ?? close_r {
        T _ → {
            = . st closed T
            ^ @ !v NurlDbErr { T 0 }
        }
        F _ → ^ @ !v NurlDbErr { F ( __db_io ) }
    }
}

@ log_free_closed LogManager lm → v {
    : *LogState st # *LogState . lm ctl
    ( string_free . st home )
    ( nurl_free . lm ctl )
}

@ log_close LogManager lm → !v NurlDbErr {
    : !v NurlDbErr close_r ( log_close_keep_state lm )
    ?? close_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            ( log_free_closed lm )
            ^ @ !v NurlDbErr { T 0 }
        }
    }
}

@ log_sync LogManager lm → !v NurlDbErr {
    : *LogState st # *LogState . lm ctl
    ? . st closed {
        ^ @ !v NurlDbErr { F ( __db_io ) }
    } {}
    ? ( fault_should_fail ( fault_wal_sync ) ) {
        ^ @ !v NurlDbErr { F ( __db_io ) }
    } {}
    : !v IoErr sync_r ( durable_file_sync . st file )
    ?? sync_r {
        T _ → ^ @ !v NurlDbErr { T 0 }
        F _ → ^ @ !v NurlDbErr { F ( __db_io ) }
    }
}

@ log_checkpoint_sync LogManager lm → !v NurlDbErr {
    ? ( fault_should_fail ( fault_checkpoint_sync ) ) {
        ^ @ !v NurlDbErr { F ( __db_io ) }
    } {}
    ^ ( log_sync lm )
}

@ __log_rotate_if_needed LogManager lm i record_len → !v NurlDbErr {
    : *LogState st # *LogState . lm ctl
    ? . st closed {
        ^ @ !v NurlDbErr { F ( __db_io ) }
    } {}
    ? & > . st current_offset 0 > + . st current_offset record_len . st log_file_max {
        : i next_file + . st current_file 1
        : !DurableFile NurlDbErr new_file_r ( __open_file ( string_data . st home ) next_file )
        ?? new_file_r {
            F e → ^ @ !v NurlDbErr { F e }
            T nf → {
        : !v IoErr sync_r ( durable_file_sync . st file )
                ?? sync_r {
                    T _ → {}
                    F _ → {
                        : !v IoErr _ ( durable_file_close nf )
                        ^ @ !v NurlDbErr { F ( __db_io ) }
                    }
                }
                ? ( fault_should_fail ( fault_close ) ) {
                    : !v IoErr _ ( durable_file_close nf )
                    ^ @ !v NurlDbErr { F ( __db_io ) }
                } {}
        : !v IoErr close_r ( durable_file_close . st file )
                ?? close_r {
                    T _ → {}
                    F _ → {
                        : !v IoErr _ ( durable_file_close nf )
                        ^ @ !v NurlDbErr { F ( __db_io ) }
                    }
                }
                = . st current_file next_file
                = . st current_offset 0
                = . st file nf
            }
        }
    } {}
    ^ @ !v NurlDbErr { T 0 }
}

@ log_append_record LogManager lm i kind i txn_id i db_id ( Vec u ) payload → !i NurlDbErr {
    : *LogState st # *LogState . lm ctl
    ? . st closed {
        ^ @ !i NurlDbErr { F ( __db_io ) }
    } {}
    : i lsn . st next_lsn
    : NdbRecord rec @ NdbRecord { kind lsn txn_id db_id payload }
    : ( Vec u ) encoded ( format_encode_record rec )
    : i record_len ( vec_len [u] encoded )
    : ~ b checkpoint_kind F
    ? | == kind ( ndb_record_checkpoint ) == kind ( ndb_record_page_checkpoint ) {
        = checkpoint_kind T
    } {}
    ? ( fault_should_fail ( fault_wal_append ) ) {
        ( vec_free [u] encoded )
        ^ @ !i NurlDbErr { F ( __db_io ) }
    } {}
    ? checkpoint_kind {
        ? ( fault_should_fail ( fault_checkpoint_append ) ) {
            ( vec_free [u] encoded )
            ^ @ !i NurlDbErr { F ( __db_io ) }
        } {}
    } {}
    : !v NurlDbErr rot ( __log_rotate_if_needed lm record_len )
    ?? rot {
        F e → {
            ( vec_free [u] encoded )
            ^ @ !i NurlDbErr { F e }
        }
        T _ → {}
    }
    : !i IoErr off_r ( durable_file_append . st file encoded )
    ( vec_free [u] encoded )
    ?? off_r {
        F _ → ^ @ !i NurlDbErr { F ( __db_io ) }
        T _ → {
            = . st current_offset + . st current_offset record_len
            = . st next_lsn + . st next_lsn 1
            ?? . st durability {
                Sync → {
                    ? ( fault_should_fail ( fault_wal_sync ) ) {
                        ^ @ !i NurlDbErr { F @ NurlDbErr { DbDurabilityAmbiguous } }
                    } {}
                    : !v IoErr sy ( durable_file_sync . st file )
                    ?? sy { T _ → {} F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbDurabilityAmbiguous } } }
                }
                _ → {}
            }
            ^ @ !i NurlDbErr { T lsn }
        }
    }
}

@ log_next_lsn LogManager lm → i {
    : *LogState st # *LogState . lm ctl
    ^ . st next_lsn
}

@ log_current_file LogManager lm → i {
    : *LogState st # *LogState . lm ctl
    ^ . st current_file
}
