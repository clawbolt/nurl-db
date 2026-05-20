// nurl-db/src/cleaner.nu — conservative log space reclamation.

$ `stdlib/core/vec.nu`
$ `stdlib/std/fs.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/recovery.nu`

pub : CleanerFileUtilization {
    i file_id
    i byte_count
    i live_bytes
    i obsolete_bytes
}

pub : CleanerStats {
    i files_before
    i files_after
    i bytes_before
    i bytes_after
    i files_removed
    i bytes_removed
    i obsolete_bytes
    i checkpoint_lsn
}

@ __cleaner_sum_sizes s home ( Vec i ) ids → !i NurlDbErr {
    : ~ i total 0
    : i n ( vec_len [i] ids )
    : ~ i k 0
    ~ < k n {
        : ?i got ( vec_get [i] ids k )
        ?? got {
            T file_id → {
                : !i NurlDbErr size_r ( log_file_size home file_id )
                ?? size_r {
                    T size → = total + total size
                    F e → ^ @ !i NurlDbErr { F e }
                }
            }
            F _ → {}
        }
        = k + k 1
    }
    ^ @ !i NurlDbErr { T total }
}

pub @ cleaner_file_utilization_home s home → !( Vec CleanerFileUtilization ) NurlDbErr {
    : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_home home )
    ?? info_r {
        F e → ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F e }
        T info → {
            : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids home )
            ?? ids_r {
                F e → ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F e }
                T ids → {
                    : ( Vec CleanerFileUtilization ) out ( vec_new [CleanerFileUtilization] )
                    : i n ( vec_len [i] ids )
                    : ~ i k 0
                    ~ < k n {
                        : ?i got ( vec_get [i] ids k )
                        ?? got {
                            T file_id → {
                                : !i NurlDbErr size_r ( log_file_size home file_id )
                                ?? size_r {
                                    F e → {
                                        ( vec_free [i] ids )
                                        ( vec_free [CleanerFileUtilization] out )
                                        ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { F e }
                                    }
                                    T size → {
                                        : ~ i live size
                                        : ~ i obsolete 0
                                        ? & > . info latest_checkpoint_lsn 0 < file_id . info latest_checkpoint_file {
                                            = live 0
                                            = obsolete size
                                        } {}
                                        ( vec_push [CleanerFileUtilization] out @ CleanerFileUtilization {
                                            file_id
                                            size
                                            live
                                            obsolete
                                        } )
                                    }
                                }
                            }
                            F _ → {}
                        }
                        = k + k 1
                    }
                    ( vec_free [i] ids )
                    ^ @ !( Vec CleanerFileUtilization ) NurlDbErr { T out }
                }
            }
        }
    }
}

@ __cleaner_obsolete_bytes s home → !i NurlDbErr {
    : !( Vec CleanerFileUtilization ) NurlDbErr util_r ( cleaner_file_utilization_home home )
    ?? util_r {
        F e → ^ @ !i NurlDbErr { F e }
        T util → {
            : ~ i total 0
            : i n ( vec_len [CleanerFileUtilization] util )
            : ~ i k 0
            ~ < k n {
                : ?CleanerFileUtilization got ( vec_get [CleanerFileUtilization] util k )
                ?? got {
                    T u → = total + total . u obsolete_bytes
                    F _ → {}
                }
                = k + k 1
            }
            ( vec_free [CleanerFileUtilization] util )
            ^ @ !i NurlDbErr { T total }
        }
    }
}

@ __cleaner_retire_before_checkpoint_file s home i checkpoint_file i checkpoint_lsn → !CleanerStats NurlDbErr {
    ? <= checkpoint_lsn 0 {
        ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_home home )
    ?? info_r {
        F e → ^ @ !CleanerStats NurlDbErr { F e }
        T info → {
            ? < . info latest_checkpoint_lsn checkpoint_lsn {
                ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            : !( Vec i ) NurlDbErr ids_r ( log_list_file_ids home )
            ?? ids_r {
                F e → ^ @ !CleanerStats NurlDbErr { F e }
                T ids → {
                    : !i NurlDbErr before_size_r ( __cleaner_sum_sizes home ids )
                    ?? before_size_r {
                        F e → {
                            ( vec_free [i] ids )
                            ^ @ !CleanerStats NurlDbErr { F e }
                        }
                        T bytes_before → {
                            : !i NurlDbErr obsolete_r ( __cleaner_obsolete_bytes home )
                            ?? obsolete_r {
                                F e → {
                                    ( vec_free [i] ids )
                                    ^ @ !CleanerStats NurlDbErr { F e }
                                }
                                T obsolete_bytes → {
                                    : ~ i files_removed 0
                                    : ~ i bytes_removed 0
                                    : i files_before ( vec_len [i] ids )
                                    : ~ i k 0
                                    ~ < k files_before {
                                        : ?i got ( vec_get [i] ids k )
                                        ?? got {
                                            T file_id → {
                                                ? < file_id checkpoint_file {
                                                    : !i NurlDbErr size_r ( log_file_size home file_id )
                                                    ?? size_r {
                                                        F e → {
                                                            ( vec_free [i] ids )
                                                            ^ @ !CleanerStats NurlDbErr { F e }
                                                        }
                                                        T size → {
                                                            : !v NurlDbErr del_r ( log_delete_file home file_id )
                                                            ?? del_r {
                                                                F e → {
                                                                    ( vec_free [i] ids )
                                                                    ^ @ !CleanerStats NurlDbErr { F e }
                                                                }
                                                                T _ → {
                                                                    = files_removed + files_removed 1
                                                                    = bytes_removed + bytes_removed size
                                                                }
                                                            }
                                                        }
                                                    }
                                                } {}
                                            }
                                            F _ → {}
                                        }
                                        = k + k 1
                                    }
                                    ( vec_free [i] ids )
                                    : !v IoErr sync_r ( dir_sync home )
                                    ?? sync_r { T _ → {} F _ → {} }
                                    : !( Vec i ) NurlDbErr after_ids_r ( log_list_file_ids home )
                                    ?? after_ids_r {
                                        F e → ^ @ !CleanerStats NurlDbErr { F e }
                                        T after_ids → {
                                            : !i NurlDbErr after_size_r ( __cleaner_sum_sizes home after_ids )
                                            ?? after_size_r {
                                                F e → {
                                                    ( vec_free [i] after_ids )
                                                    ^ @ !CleanerStats NurlDbErr { F e }
                                                }
                                                T bytes_after → {
                                                    : CleanerStats stats @ CleanerStats {
                                                        files_before
                                                        ( vec_len [i] after_ids )
                                                        bytes_before
                                                        bytes_after
                                                        files_removed
                                                        bytes_removed
                                                        obsolete_bytes
                                                        checkpoint_lsn
                                                    }
                                                    ( vec_free [i] after_ids )
                                                    ^ @ !CleanerStats NurlDbErr { T stats }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

pub @ cleaner_retire_before_checkpoint_lsn s home i checkpoint_lsn → !CleanerStats NurlDbErr {
    ? <= checkpoint_lsn 0 {
        ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
    } {}
    : !RecoveryInfo NurlDbErr info_r ( recovery_inspect_home home )
    ?? info_r {
        F e → ^ @ !CleanerStats NurlDbErr { F e }
        T info → {
            ? != . info latest_checkpoint_lsn checkpoint_lsn {
                ^ @ !CleanerStats NurlDbErr { F @ NurlDbErr { DbBadFormat } }
            } {}
            : !i NurlDbErr file_r ( log_record_file_for_lsn home checkpoint_lsn )
            ?? file_r {
                F e → ^ @ !CleanerStats NurlDbErr { F e }
                T checkpoint_file → {
                    ^ ( __cleaner_retire_before_checkpoint_file home checkpoint_file checkpoint_lsn )
                }
            }
        }
    }
}
