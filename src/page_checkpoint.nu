// nurl-db/src/page_checkpoint.nu — PageV2 root-map checkpoint authority.

$ `stdlib/core/vec.nu`
$ `nurl-db/src/errors.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/page_catalog.nu`

pub @ page_checkpoint_payload_version ( Vec u ) payload → !i NurlDbErr {
    ^ ( page_catalog_payload_version payload )
}

pub @ page_checkpoint_publish_snapshot PageCatalog catalog LogManager log → !i NurlDbErr {
    ^ ( page_catalog_checkpoint catalog log )
}

pub @ page_checkpoint_publish_home PageCatalog catalog LogManager log s home → !i NurlDbErr {
    ^ ( page_catalog_checkpoint_home catalog log home )
}

pub @ page_checkpoint_load_payload PageCatalog catalog ( Vec u ) payload → !v NurlDbErr {
    ^ ( page_catalog_load_payload catalog payload )
}

pub @ page_checkpoint_load_payload_home PageCatalog catalog ( Vec u ) payload s home i checkpoint_lsn → !v NurlDbErr {
    ^ ( page_catalog_load_payload_home catalog payload home checkpoint_lsn )
}
