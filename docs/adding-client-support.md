# Adding support for a new UO client version

This guide has moved to the documentation site, in the **Developer guide** section:

**<https://docs.easyuo-reforged.com/developers/>**

- [How client support works](https://docs.easyuo-reforged.com/developers/client-tables/):
  the `C_` / `E_` / `B_` / `F_` values, fixed-base and relocatable builds, milestones, `ModernBuilds`
  and the runtime scan.
- [Add a new client](https://docs.easyuo-reforged.com/developers/adding-a-client/): the
  workflow step by step, including where the snippet goes in `uoclidata.pas` (milestones,
  `VersionIndex`, `ModernBuilds`), the unit test and the self-test.
- [Using EUOMigrate](https://docs.easyuo-reforged.com/developers/euomigrate/) and the
  [EUOMigrate reference](https://docs.easyuo-reforged.com/developers/euomigrate-reference/).
- [Deriving values by hand](https://docs.easyuo-reforged.com/developers/manual-derivation/):
  EUOUpdater, the scan-string format, `{SYSMSGSTR_CHECK}`, relocatable builds, writing signatures and
  [the buff bar](https://docs.easyuo-reforged.com/developers/manual-derivation/#the-buff-bar).

The site's source is in [`website/`](../website/).
