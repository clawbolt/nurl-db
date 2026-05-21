// nurl-db/src/page_replay.nu — PageV2 root-map plus WAL replay boundary.

$ `nurl-db/src/errors.nu`
$ `nurl-db/src/log.nu`
$ `nurl-db/src/page_catalog.nu`
$ `nurl-db/src/page_recovery.nu`

pub @ page_replay_recover_scan_with_home LogScanResult scan i page_size s home b has_home → !PageCatalog NurlDbErr {
    ^ ( page_recover_scan_with_home scan page_size home has_home )
}

pub @ page_replay_recover_scan LogScanResult scan i page_size → !PageCatalog NurlDbErr {
    ^ ( page_recover_scan scan page_size )
}

pub @ page_replay_recover_home s home i page_size → !PageCatalog NurlDbErr {
    ^ ( page_recover_home home page_size )
}
