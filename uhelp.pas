unit uhelp;

{
  Last update Hans Otten, December 2026

  MIT License

  Copyright (c) 2026 Hans Otten

  Permission is hereby granted, free of charge, to any person obtaining a copy
  of this software and associated documentation files (the "Software"), to deal
  in the Software without restriction, including without limitation the rights
  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions:

  The above copyright notice and this permission notice shall be included in all
  copies or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
  SOFTWARE.
  }


{ Help window }

{$mode objfpc}{$H+}

interface

procedure ShowHelpWindow ;

implementation

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls ;

const
  HelpText : array[0 .. 73] of string = (
    'THE BOARD',
    '',
    'Click on a switch to move it. Keep the mouse on a switch to see what it',
    'does. The window can be made larger or smaller.',
    '',
    '  Data and address switches   up is 1, down is 0',
    '  RUN    left: halt           right: run',
    '  RST    left: normal         right: reset',
    '  LOAD   click: goes to the left and back, stores the data switches',
    '  NMI    left: normal         right: interrupt, at the moment of moving',
    '  ROM    left: normal         right: the CPU cannot write to memory',
    '',
    'LOAD, data and address switches only work with RUN at the left.',
    '',
    '',
    'LOOK AT MEMORY',
    '',
    'RUN at the left. Set the address switches. The data LEDs show the memory.',
    '',
    '',
    'ENTER A PROGRAM AND RUN IT',
    '',
    'The shortest program of the manual, a jump to itself at location 01:',
    '',
    '  Address  Data              Address in binary',
    '    01      4C  0100 1100       000 0001',
    '    02      01  0000 0001       000 0010',
    '    03      00  0000 0000       000 0011',
    '    7C      01  0000 0001       111 1100  start address, low',
    '    7D      00  0000 0000       111 1101  start address, high',
    '',
    '1. RUN at the left.',
    '2. Set address and data switches, click LOAD. Repeat for each byte.',
    '3. RST to the right, RUN to the right, RST to the left. It runs.',
    '',
    'To stop: RST to the right, RUN to the left. Set RST to the left again',
    'before the next start.',
    '',
    '',
    'WHAT TO KNOW',
    '',
    'There is no ROM. The 128 bytes of RAM are found in all pages, so the',
    'stack and the vectors are in the same 128 bytes:',
    '  7A 7B  NMI vector',
    '  7C 7D  reset vector',
    '  7E 7F  IRQ and BRK vector',
    'Without a reset the CPU starts anywhere, as the real one.',
    '',
    'The LEDs show all that is on the buses. A LED that is on for a part of',
    'the time is less bright.',
    '',
    'The output pins have no LED, see the status bar. Any access to page 02',
    'makes the page 2 pin high, any access to page 01 (also the stack!) makes',
    'it low. If the pin changes quickly the frequency is shown.',
    '',
    'The CPU runs at 1 MHz. The clock of a real OSI 300 is an RC network and',
    'is slower, so times and tones are different.',
    '',
    '',
    'MENU',
    '',
    'Stop    freezes the simulator, to use the debugger',
    'Run     continues',
    'Debugger',
    '  Step, breakpoints, trace, disassembly, change memory and registers,',
    '  load and save files: File, Load file in memory.',
    '  Choose Stop in the menu before you use step or run in the debugger.',
    '  The debugger steps the CPU also when RUN is at the left. With RST at',
    '  the right nothing happens, as on the real board.',
    '  Addresses are 0000 - FFFF. All pages show the same 128 bytes.',
    '',
    '',
    'Manual, circuit diagram and photos: OSI 300 on the website',
    '') ;

var
  HelpForm : TForm = nil ;

procedure ShowHelpWindow ;
var
  memo : TMemo ;
  cnt  : integer ;
begin
  if HelpForm = nil
    then
      begin
        HelpForm := TForm.CreateNew(Application) ;
        HelpForm.Caption := 'How to use the OSI 300' ;
        HelpForm.SetBounds(120, 60, HelpForm.Scale96ToForm(660),
                           HelpForm.Scale96ToForm(620)) ;
        HelpForm.Position := poMainFormCenter ;
        memo := TMemo.Create(HelpForm) ;
        memo.Parent := HelpForm ;
        memo.Align := alClient ;
        memo.ReadOnly := true ;
        memo.WordWrap := false ;
        memo.ScrollBars := ssAutoBoth ;
        memo.Font.Name := 'Courier New' ;
        memo.Font.Size := 10 ;
        memo.Lines.BeginUpdate ;
        for cnt := low(HelpText) to high(HelpText) do
          memo.Lines.Add(HelpText[cnt]) ;
        memo.Lines.EndUpdate ;
        memo.SelStart := 0 ;
      end;
  HelpForm.Show ;
  HelpForm.BringToFront ;
end;

end.
