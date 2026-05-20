// nurl-db/src/backup.nu — close-required backup and restore helpers.

$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/page_file.nu`
$ `nurl-db/src/env.nu`
$ `nurl-db/src/verify.nu`

pub : BackupStats {
    i files_copied
    i bytes_copied
    i log_files_copied
    b verified
}

@ __backup_copy_file s from s to b required → !i NurlDbErr {
    ? ! ( file_exists from ) {
        ? required { ^ @ !i NurlDbErr { F @ NurlDbErr { DbIo } } } {}
        ^ @ !i NurlDbErr { T 0 }
    } {}
    : !( Vec u ) IoErr read_r ( read_file_bytes from )
    ?? read_r {
        F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbIo } }
        T bytes → {
            : i n ( vec_len [u] bytes )
            : !v IoErr write_r ( write_file_bytes to bytes )
            ( vec_free [u] bytes )
            ?? write_r {
                T _ → ^ @ !i NurlDbErr { T n }
                F _ → ^ @ !i NurlDbErr { F @ NurlDbErr { DbIo } }
            }
        }
    }
}

@ __backup_copy_optional_named s source s target s name → !i NurlDbErr {
    : String from ( path_join source name )
    : String to ( path_join target name )
    : !i NurlDbErr copied ( __backup_copy_file ( string_data from ) ( string_data to ) F )
    ( string_free from )
    ( string_free to )
    ^ copied
}

pub @ backup_home s source s target → !BackupStats NurlDbErr {
    ? ( fault_should_fail ( fault_backup ) ) {
        ^ @ !BackupStats NurlDbErr { F @ NurlDbErr { DbIo } }
    } {}
    ? ( env_home_is_open source ) {
        ^ @ !BackupStats NurlDbErr { F @ NurlDbErr { DbBackupRequiresClosed } }
    } {}
    : String owner_lock ( env_owner_lock_path source )
    ? ( file_exists ( string_data owner_lock ) ) {
        ( string_free owner_lock )
        ^ @ !BackupStats NurlDbErr { F @ NurlDbErr { DbBackupRequiresClosed } }
    } {}
    ( string_free owner_lock )
    ? ( file_exists target ) {
        ^ @ !BackupStats NurlDbErr { F @ NurlDbErr { DbBackupTargetExists } }
    } {}
    : !v IoErr mk ( dir_create target )
    ?? mk {
        F _ → ^ @ !BackupStats NurlDbErr { F @ NurlDbErr { DbIo } }
        T _ → {
            : ~ i files 0
            : ~ i bytes 0
            : ~ i logs 0
            : !i NurlDbErr manifest_bytes ( __backup_copy_optional_named source target `MANIFEST` )
            ?? manifest_bytes {
                F e → ^ @ !BackupStats NurlDbErr { F e }
                T n → { ? > n 0 { = files + files 1 = bytes + bytes n } {} }
            }
            : String page_name ( page_file_name )
            : !i NurlDbErr page_bytes ( __backup_copy_optional_named source target ( string_data page_name ) )
            ( string_free page_name )
            ?? page_bytes {
                F e → ^ @ !BackupStats NurlDbErr { F e }
                T n → { ? > n 0 { = files + files 1 = bytes + bytes n } {} }
            }
            : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids source )
            ?? ids_r {
                F e → ^ @ !BackupStats NurlDbErr { F e }
                T ids → {
                    : ~ i k 0
                    ~ < k ( vec_len [i] ids ) {
                        : ?i id_opt ( vec_get [i] ids k )
                        ?? id_opt {
                            T file_id → {
                                : String from ( log_file_path source file_id )
                                : String to ( log_file_path target file_id )
                                : !i NurlDbErr copied ( __backup_copy_file ( string_data from ) ( string_data to ) T )
                                ( string_free from )
                                ( string_free to )
                                ?? copied {
                                    F e → {
                                        ( vec_free [i] ids )
                                        ^ @ !BackupStats NurlDbErr { F e }
                                    }
                                    T n → {
                                        = files + files 1
                                        = logs + logs 1
                                        = bytes + bytes n
                                    }
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( vec_free [i] ids )
                    : !v IoErr _ ( dir_sync target )
                    : !VerifyReport NurlDbErr verify_r ( verify_home target )
                    ?? verify_r {
                        F e → ^ @ !BackupStats NurlDbErr { F e }
                        T _ → ^ @ !BackupStats NurlDbErr { T @ BackupStats { files bytes logs T } }
                    }
                }
            }
        }
    }
}

pub @ restore_home s backup s target → !BackupStats NurlDbErr {
    ^ ( backup_home backup target )
}
