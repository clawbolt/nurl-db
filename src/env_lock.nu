// nurl-db/src/env_lock.nu — production owner lock boundary.

$ `stdlib/core/string.nu`
$ `stdlib/std/fs.nu`
$ `stdlib/std/path.nu`
$ `nurl-db/src/errors.nu`

: EnvOwnerLock {
    String path
    b held
}

@ env_owner_lock_none → EnvOwnerLock {
    ^ @ EnvOwnerLock { ( string_new ) F }
}

@ env_owner_lock_path s home → String {
    ^ ( path_join home `owner.lock` )
}

@ __env_lock_ensure_home s home → !v NurlDbErr {
    ? ( file_exists home ) {
        ^ @ !v NurlDbErr { T 0 }
    } {}
    : !v IoErr created ( dir_create home )
    ?? created {
        T _ → {
            : !v IoErr _ ( dir_sync home )
            ^ @ !v NurlDbErr { T 0 }
        }
        F e → {
            ?? e {
                AlreadyExists → ^ @ !v NurlDbErr { T 0 }
                _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
            }
        }
    }
}

@ env_owner_lock_acquire s home → !EnvOwnerLock NurlDbErr {
    : !v NurlDbErr home_r ( __env_lock_ensure_home home )
    ?? home_r {
        F e → ^ @ !EnvOwnerLock NurlDbErr { F e }
        T _ → {
            : String lock_path ( env_owner_lock_path home )
            : !v IoErr made ( dir_create ( string_data lock_path ) )
            ?? made {
                T _ → {
                    : !v IoErr _ ( dir_sync home )
                    ^ @ !EnvOwnerLock NurlDbErr { T @ EnvOwnerLock { lock_path T } }
                }
                F e → {
                    ( string_free lock_path )
                    ?? e {
                        AlreadyExists → ^ @ !EnvOwnerLock NurlDbErr { F @ NurlDbErr { DbEnvOpen } }
                        _ → ^ @ !EnvOwnerLock NurlDbErr { F @ NurlDbErr { DbIo } }
                    }
                }
            }
        }
    }
}

@ env_owner_lock_release EnvOwnerLock lock → !v NurlDbErr {
    ? . lock held {
        ? ( fault_should_fail ( fault_lock_cleanup ) ) {
            ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
        } {}
        ? ( file_exists ( string_data . lock path ) ) {
            : !v IoErr removed ( dir_remove ( string_data . lock path ) )
            ?? removed {
                T _ → {}
                F _ → ^ @ !v NurlDbErr { F @ NurlDbErr { DbIo } }
            }
        } {}
    } {}
    ( string_free . lock path )
    ^ @ !v NurlDbErr { T 0 }
}
