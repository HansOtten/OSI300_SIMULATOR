# OSI 300 Simulator

Simulator of the Ohio Scientific Model 300 Computer Trainer (1976): a 6502, 128 bytes of RAM, slide switches and LEDs. No ROM, no monitor.

![OSI 300 Simulator](screenshot.jpg)

The main screen is a photo of a real OSI 300. The switches move with a mouse click, the LEDs show the address and data bus as on the real board.

Member of the family of the KIM-1, TIM/Jolt and SYM-1 simulators, with the same CPU emulation and debugger.

## Use

- **Data and address switches**: up is 1, down is 0
- **RUN**: left is halt, right is run
- **RST**: right is reset
- **LOAD**: click, the data switches are stored in memory (RUN at the left)
- **NMI**: from left to right is an interrupt
- **ROM**: right is write protect

Enter a program with RUN at the left, the start address at 7C (low) and 7D (high). Then RST right, RUN right, RST left.

Menu: Run and Stop of the simulator, Debugger, Help. Use Stop before you step or run in the debugger. The debugger can load and save files, also MOS papertape: File, Load file in memory.

## What is simulated

- Only A0 - A6 are connected to the RAM: all pages, the stack and the vectors are in the same 128 bytes
- LEDs: each bus cycle counts, a LED that is on for a part of the time is less bright
- Output latch: page 02 sets the page 2 pin high, page 01 (also the stack) low. The status bar shows the pins, or the frequency
- No reset at power on, the RAM starts with a fixed pattern
- The CPU runs at 1 MHz. The RC clock of a real OSI 300 is slower. See `ClockKHz` in `uosi300.pas`

Not simulated: the IRQ pin (the debugger has an IRQ button), the SO input, undocumented opcodes. If both output pins are low, after a vector fetch or access to page 03, the page 1 pin becomes high at the next access to page 00. On the real board this cannot be predicted.

## Build

Lazarus 3.0 or newer, no extra packages. Open `OSI300SIM.lpi`, Run, Build. Built and tested on Linux x86-64 (GTK2), cross-built for 64 bit Windows.

`test/ositest.lpi` runs the programs of the OSI 300 manual with the switches and checks the results.

## Units

Shared with the other simulators, `OSI300SIM` is defined in the project options: u6502cpu, udebugwindow, udisassemble6502, ufileload, ufilesave, loadhexformats, savehexformats, ufillmemory, uhexsearch, umovecopymemory, uprofiler, usymboltable, uwatchbreak

Only for the OSI 300: uosi300 (hardware), uboard (photo, switches, LEDs), umainosi300sim, uhelp

## Credits

Photo of the OSI 300: Commodore Z, 2025, https://www.commodorez.com/osi.html#300

See [http://retro.hansotten.nl](http://retro.hansotten.nl/6502-sbc/osi-300-trainer/) for information on the OSI 300 trainer

MIT License, Copyright (c) 2026 Hans Otten. The license is not for the photo.
