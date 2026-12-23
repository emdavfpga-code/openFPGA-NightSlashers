How to make nslasheru.rom for the Night Slashers core
=====================================================

The core loads one file from this folder: nslasheru.rom, 13,959,168 bytes,
MD5 5d24e4196f8b460d71abab0d96715c5a. Build it from your own MAME sets:

  nslasheru.zip   the US version: 00.f1, 01.f2, 02.l18
  nslasher.zip    the parent set: graphics and samples, mbh-00.8c to mbh-11.16l

A merged nslasher.zip that also holds the US files works on its own.

1. Install Python 3 from python.org if you don't have it.
2. On your computer, open a terminal in the extracted release folder and run
   (use python3 on macOS and Linux):

     py -3 Tools/NightSlashers/build_rom.py C:\Roms\nslasheru.zip C:\Roms\nslasher.zip

   It finds each chip by checksum, checks the finished file and writes
   Assets/nslashers/common/nslasheru.rom in the release folder.
3. Copy the release's Assets, Cores and Platforms folders to your microSD.

Any MRA tool can also build it from a merged nslasher.zip with
Assets/nslashers/EmDav.NightSlashers/Night Slashers (US Rev 1.2).mra.

No ROM data is included with this core.
