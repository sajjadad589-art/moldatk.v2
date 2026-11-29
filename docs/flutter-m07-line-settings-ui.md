# M07 line settings interface

Owner-only create and metadata edit dialog uses scoped immutable commands, pending financial slot guards, server version and capacity validation, explicit confirmation, fresh read after save. Flag ENABLE_STAGING_LINE_SETTINGS_RPC is off by default. No rename, deletion, tariff edits, or financial updates. An unknown result requires fresh read before any new attempt; no automatic retry. Hosted staging and full integration tests remain. Normalizes previously verified line command formatting.
