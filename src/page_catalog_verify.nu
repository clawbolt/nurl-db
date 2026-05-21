// nurl-db/src/page_catalog_verify.nu — PageV2 catalog-level invariant checks.

$ `nurl-db/src/errors.nu`
$ `nurl-db/src/page_catalog.nu`

pub @ page_catalog_verify_structural PageCatalog catalog → !v NurlDbErr {
    ^ ( page_catalog_verify catalog )
}

pub @ page_catalog_verify_space PageCatalog catalog → !v NurlDbErr {
    ^ ( page_catalog_verify_space_policy catalog )
}

pub @ page_catalog_verify_all PageCatalog catalog → !v NurlDbErr {
    : !v NurlDbErr structure_r ( page_catalog_verify_structural catalog )
    ?? structure_r {
        F e → ^ @ !v NurlDbErr { F e }
        T _ → {
            : !v NurlDbErr space_r ( page_catalog_verify_space catalog )
            ?? space_r {
                F e → ^ @ !v NurlDbErr { F e }
                T _ → ^ @ !v NurlDbErr { T 0 }
            }
        }
    }
}
