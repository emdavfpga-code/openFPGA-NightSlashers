# Building the core

The project targets the Analogue Pocket's Cyclone V 5CEBA4F23C8. The release was built with Quartus Prime Lite 23.1std with Cyclone V support.

From `fpga`, with Quartus on your PATH:

```
quartus_map ap_core
quartus_fit ap_core
quartus_asm ap_core
quartus_sta ap_core
```

Then convert the result to the Pocket's bit order:

```
python ../tools/rbf_to_rbf_r.py output_files/ap_core.rbf ../pkg/Cores/EmDav.NightSlashers/bitstream.rbf_r
```

## v1.0.0

| | |
| --- | --- |
| Fitter seed | 1 |
| Worst setup slack | +0.095 ns at 85 °C, +0.286 ns at 0 °C (slow models) |
| Worst hold slack | +0.016 ns |
| ALMs | 14,129 of 18,480 |
| M10K blocks | 286 of 308 |
| `bitstream.rbf_r` SHA-256 | `34f30b68da39cba543270b43b2d6af4c4b26a3e1f6e515714edc3ee99ee6dd7a` |

Every constrained path meets setup and hold in all four timing corners. The PSRAM and SRAM pins are controlled by wait states, and the APF bridge data pins have no published timing, so those are not covered.

## Package

`pkg` is the release ZIP's contents. Pushing a tag such as `v1.0.0` runs `.github/workflows/release.yml`, which checks the package and publishes the ZIP.
