# Night Slashers for Analogue Pocket

**v1.0.0 · Pocket port by EmDav**

![Night Slashers](docs/images/nslashers.png)

The 1993 Night Slashers arcade game by Data East, US version, under **Arcade → Night Slashers**. Based on [rmonic79's Night Slashers core for MiSTer](https://github.com/MiSTer-devel/Arcade-NightSlashers_MiSTer).

[Download the latest release](https://github.com/emdavfpga-code/openFPGA-NightSlashers/releases/latest)

## Install

1. Download the ZIP from [Releases](https://github.com/emdavfpga-code/openFPGA-NightSlashers/releases) and extract it on your computer.
2. Build `nslasheru.rom` from your own MAME sets (below). The release contains no game ROMs.
3. Merge the **Assets**, **Cores** and **Platforms** folders into the root of your Pocket microSD. Keep **Tools** on your computer.
4. Eject the card safely, start the Pocket and open **openFPGA → Arcade → Night Slashers**.

## Build the ROM

You need Python 3 and two MAME sets: `nslasheru.zip` (the US version) and its parent `nslasher.zip`. A merged `nslasher.zip` works on its own. From the extracted release folder on Windows:

```powershell
py -3 Tools\NightSlashers\build_rom.py C:\Roms\nslasheru.zip C:\Roms\nslasher.zip
```

On macOS or Linux, use `python3 Tools/NightSlashers/build_rom.py` with your own paths. The builder finds each chip by checksum, checks the finished file and writes it to `Assets/nslashers/common/`.

| File | Size | MD5 |
| --- | --- | --- |
| `Assets/nslashers/common/nslasheru.rom` | 13,959,168 bytes | `5d24e4196f8b460d71abab0d96715c5a` |

The matching MRA is `Assets/nslashers/EmDav.NightSlashers/Night Slashers (US Rev 1.2).mra`. It uses a merged `nslasher.zip`. The chips stay encrypted in the file, and the core decrypts them while loading.

## Controls

| Pocket | Function |
| --- | --- |
| D-pad | Move |
| B / A | Attack / jump |
| X or Y | Special |
| Select / Start | Insert coin / start |

Buttons can be remapped in the Pocket's controls menu.

## Core Settings

- **Screen:** 4:3 Arcade or Full Screen
- **Game settings:** difficulty, lives, player life, number of players, free play, demo sounds and violence. They take effect after **Reset Game**.
- **Pause in Menu**
- **Service Menu** and **Reset Game**

## Saving

High scores and the game's own service menu settings are saved when you quit the core from the Pocket's menu. The original arcade board forgot its scores at power-off, so this is an addition. If you change a game setting in Core Settings, those settings replace the ones made in the service menu.

## Screenshots

Taken on an Analogue Pocket.

<p>
  <img src="docs/images/screenshots/how-to-play.png" width="400" height="300" alt="How to play screen with the Night Slashers logo">
  <img src="docs/images/screenshots/gameplay.png" width="400" height="300" alt="Gameplay">
  <img src="docs/images/screenshots/gameplay-2.png" width="400" height="300" alt="Fighting zombies in the first stage">
</p>

## Known limits

- **US version only.**
- **Sleep is not supported.**
- **Tested on one Pocket.** The later stages, and two- and three-player games on the Dock, have not been checked. Saving of service menu settings has only been checked in simulation.

If you report a problem, please include the Pocket OS version, the core version and where in the game it happens.

## Support

This core is free and always will be. If you'd like to support my Pocket porting work, you can [buy me a coffee](https://buymeacoffee.com/emdavfpgav).

<a href="https://buymeacoffee.com/emdavfpgav"><img src="https://raw.githubusercontent.com/emdavfpga-code/openFPGA-Battletoads/main/docs/images/buy-me-a-coffee-qr.png" alt="Buy Me a Coffee QR code" width="180"></a>

Please also consider supporting rmonic79, who made the original MiSTer core.

## Source and credits

The complete source is in [`fpga`](fpga), with a [build guide](docs/BUILD.md). See [CREDITS.md](CREDITS.md) for everyone whose work this builds on.

Licensed under [GPL-3.0](LICENSE). The game and its artwork belong to their respective rights holders.
