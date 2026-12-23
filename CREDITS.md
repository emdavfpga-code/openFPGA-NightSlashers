# Credits

- **Umberto Parisi (rmonic79)**: the [Night Slashers core for MiSTer](https://github.com/MiSTer-devel/Arcade-NightSlashers_MiSTer) (v1.8), including the board logic, the ARM CPU wrapper and the DECO chips. GPL-3.0 or later.
- **Conor Santifort**: Amber, the ARM CPU core. LGPL.
- **Jose Tejada (jotego)**: JT51, JT6295 and JTFRAME. GPL-3.0.
- **Sergey Dvodnenko (srg320), Sorgelig, David Shadoff and Gregory Estrade**: the HuC6280 CPU. GPL-3.0.
- **Martin Donlon (wickerwaka)**: the savestate modules used inside the MiSTer core. GPL-3.0.
- **Analogue**: the APF framework files in `fpga/apf` and `core_bridge_cmd.v`, under their original notices.
- **MAME**: ROM set names and checksums, the hardware reference for the DECO chips and the decryption, and the high score table's location.
- **EmDav**: the Analogue Pocket port and hardware testing.

## Changes from the MiSTer core

Modified in December 2026 for the Pocket:

- Pocket framework, ROM loading, video, audio, controls, settings and saves.
- New controllers for the Pocket's SDRAM, PSRAM and SRAM. The program and tiles are decrypted once, while the ROM loads.
- CPU, protection, audio and sprite logic reworked to meet timing at 96 MHz.
- High scores and service menu settings are kept in a save file (`fpga/core/ns_save.sv`).

Everything is GPL-3.0 unless its header says otherwise.
