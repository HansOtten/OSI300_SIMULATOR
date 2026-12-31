unit uosi300;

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


{ The OSI 300: 6502, 128 bytes of RAM (6810), switches, LEDs, output latch

  There is no ROM and no address decoding: only A0 - A6 are connected to the
  RAM, so the 128 bytes are found in each page, twice:

    0000 - 007F  RAM
    0100 - 01FF  stack, the same RAM
    FFFA - FFFF  vectors, the same RAM: 7A/7B NMI, 7C/7D reset, 7E/7F IRQ

  Output latch, a 7402 at A8 and A9, reacts on each access, read or write:

    A9 A8   page 2 pin  page 1 pin
     0  0   not changed
     0  1   low         high          page 01, also by the stack
     1  0   high        low           page 02
     1  1   low         low           page 03, also by the vectors at FFxx

  RUN  left : CPU halted (RDY), address switches drive the address bus
       right: CPU runs
  RST  right: CPU in reset, starts when the switch is back at the left
  LOAD left : data switches written to RAM, only with RUN at the left
  NMI  right: NMI, on the edge
  ROM  right: CPU cannot write to RAM
}

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils ;

const
  ClockKHz = 1000 ; { CPU clock in KHz. The real clock is an RC network }

  RAMsize  = 128 ;

  { LEDs: 0 - 7 data, 8 - 14 address, 15 run }
  LEDdata    = 0 ;
  LEDaddress = 8 ;
  LEDrun     = 15 ;

type
  TLedLevels = array[0..15] of single ; { 0 off .. 1 always on }

var
  { switches }
  DataSwitches    : byte ;
  AddressSwitches : byte ;     { A0 - A6 }
  SwitchRUN,                   { right }
  SwitchLOAD,                  { left  }
  SwitchROM       : boolean ;  { right }

  { output pins }
  OutputPage2,                 { high true }
  OutputPage1     : boolean ;  { low true  }
  OutputPulses    : int64 ;    { low to high of page 2 pin }

  CycleCount      : int64 ;    { cycles since start }

function  GetMemory(address : word) : byte ;
procedure SetMemory(address : word ; data : byte) ;

{ for the debugger and load, save, fill etcetera: 128 bytes seen as 64K }
property memory[address : word] : byte read GetMemory write SetMemory ;

{ for CPU emulation }
function  ReadMem(address : word) : byte ;
procedure writeMem(address : word ; data : byte) ;

{ one instruction, also for the debugger, the RUN switch is ignored }
procedure Onestep ;

{ switches with an action }
procedure SetRST(right : boolean) ;
procedure SetNMI(right : boolean) ;
function  SwitchRST : boolean ;
function  SwitchNMI : boolean ;

{ reset of the CPU }
procedure PressRST ;

{ power off and on }
procedure ResetOSI ;

{ CPU is not halted or in reset by the switches }
function  CPUactive : boolean ;

{ let the board work for a number of cycles }
procedure RunBoard(TimeCycles : integer) ;

{ board without clock, for the LEDs only }
procedure ShowBus(var BusAddress, BusData : byte) ;

{ brightness of the LEDs since the last call }
procedure GetLeds(var Levels : TLedLevels) ;

implementation

uses
  u6502cpu, udebugwindow, uprofiler ;

var
  RAM          : array[0 .. RAMsize - 1] of byte ;

  RSTright,
  NMIright     : boolean ;
  ResetPending,
  NMIPending   : boolean ;

  { each cycle on the bus since the last GetLeds }
  AddressCount : array[0 .. 127] of integer ;
  DataCount    : array[0 .. 255] of integer ;
  BusCycles    : integer ;
  BusAccesses  : integer ;     { in this instruction }
  Executed     : boolean ;     { instructions since the last GetLeds }

{ ---- memory ---- }

function GetMemory(address : word) : byte ;
begin
  GetMemory := RAM[address and $7F] ;
end;

procedure SetMemory(address : word ; data : byte) ;
begin
  RAM[address and $7F] := data ;
end;

procedure CountBus(address, data : byte ; number : integer) ;
begin
  inc(AddressCount[address and $7F], number) ;
  inc(DataCount[data], number) ;
  inc(BusCycles, number) ;
end;

procedure Latch(address : word) ;

{ two NOR gates of the 7402 }

begin
  case (address shr 8) and $03 of
    0 : if (not OutputPage1) and (not OutputPage2)
          then
            { from both low to memory: not predictable on the real thing }
            OutputPage1 := true ;
    1 : begin
          OutputPage2 := false ;
          OutputPage1 := true ;
        end;
    2 : begin
          if not OutputPage2
            then
              inc(OutputPulses) ;
          OutputPage2 := true ;
          OutputPage1 := false ;
        end;
    3 : begin
          OutputPage2 := false ;
          OutputPage1 := false ;
        end;
  end;
end;

procedure CheckWatches(address : word) ;
var
  wcnt : integer ;
begin
  watch_accessed := false ;
  { look up in watch_list }
  wcnt := 1 ;
  while (wcnt < max_watch) and (not watch_accessed) do
    begin
      if (address = watches_list[wcnt])
        then
          begin
            watch_accessed := true ;
            watch_address := address ;
          end ;
      wcnt := wcnt + 1 ;
    end;
end;

function ReadMem(address : word) : byte ;
var
  data : byte ;
begin
  if watches_enabled
    then
      CheckWatches(address) ;
  Latch(address) ;
  data := RAM[address and $7F] ;
  CountBus(address and $7F, data, 1) ;
  inc(BusAccesses) ;
  ReadMem := data ;
end;

procedure writeMem(address : word ; data : byte) ;
begin
  if watches_enabled
    then
      CheckWatches(address) ;
  Latch(address) ;
  if not SwitchROM
    then
      RAM[address and $7F] := data ;
  { the data LEDs show the data bus, also when it is not written }
  CountBus(address and $7F, data, 1) ;
  inc(BusAccesses) ;
end;

{ ---- CPU ---- }

procedure Finish ;

{ cycles of an instruction, interrupt or reset }

begin
  { the other cycles read the byte after the instruction }
  if cycles > BusAccesses
    then
      CountBus(PC and $7F, RAM[PC and $7F], cycles - BusAccesses) ;
  CycleCount := CycleCount + cycles ;
  TotalCycles := TotalCycles + cycles ;
  Executed := true ;
end;

procedure PressRST ;
begin
  ResetPending := false ;
  NMIPending := false ;
  cycles := 0 ;
  BusAccesses := 0 ;
  Reset6502 ;
  Finish ;
end;

procedure Onestep ;
begin
  if RSTright
    then
      begin
        { held in reset }
        cycles := 1 ;
        CycleCount := CycleCount + 1 ;
        exit ;
      end;
  if ResetPending
    then
      begin
        PressRST ;
        exit ;
      end;
  BusAccesses := 0 ;
  if NMIPending
    then
      begin
        NMIPending := false ;
        cycles := 0 ;
        NMI6502 ;
        Finish ;
        exit ;
      end;
  Onestep65 ;
  Finish ;
  DoCheckProfiler(opcode) ;
end;

{ ---- switches ---- }

procedure SetRST(right : boolean) ;
begin
  RSTright := right ;
  if right
    then
      ResetPending := true ;
end;

procedure SetNMI(right : boolean) ;
begin
  if right and (not NMIright)
    then
      NMIPending := true ;
  NMIright := right ;
end;

function SwitchRST : boolean ;
begin
  SwitchRST := RSTright ;
end;

function SwitchNMI : boolean ;
begin
  SwitchNMI := NMIright ;
end;

function CPUactive : boolean ;
begin
  CPUactive := SwitchRUN and (not RSTright) ;
end;

{ ---- the board ---- }

procedure ShowBus(var BusAddress, BusData : byte) ;
begin
  if SwitchRUN
    then
      begin
        BusAddress := PC and $7F ;
        BusData := RAM[BusAddress] ;
      end
    else
      begin
        BusAddress := AddressSwitches and $7F ;
        if SwitchLOAD
          then
            RAM[BusAddress] := DataSwitches ;
        BusData := RAM[BusAddress] ;
      end;
end;

procedure RunBoard(TimeCycles : integer) ;
var
  EndCycles : int64 ;
  BusAddress,
  BusData   : byte ;
begin
  EndCycles := CycleCount + TimeCycles ;
  if CPUactive
    then
      while CycleCount < EndCycles do
        Onestep
    else
      begin
        BusAddress := 0 ;
        BusData := 0 ;
        ShowBus(BusAddress, BusData) ;
        CountBus(BusAddress, BusData, TimeCycles) ;
        CycleCount := EndCycles ;
      end;
end;

procedure GetLeds(var Levels : TLedLevels) ;
var
  cnt, bitnr : integer ;
  BusAddress,
  BusData    : byte ;
  sum        : array[0..15] of integer ;
begin
  if BusCycles = 0
    then
      begin
        BusAddress := 0 ;
        BusData := 0 ;
        ShowBus(BusAddress, BusData) ;
        CountBus(BusAddress, BusData, 1) ;
      end;
  for cnt := 0 to 15 do
    sum[cnt] := 0 ;
  for cnt := 0 to 255 do
    if DataCount[cnt] > 0
      then
        for bitnr := 0 to 7 do
          if (cnt and (1 shl bitnr)) <> 0
            then
              inc(sum[LEDdata + bitnr], DataCount[cnt]) ;
  for cnt := 0 to 127 do
    if AddressCount[cnt] > 0
      then
        for bitnr := 0 to 6 do
          if (cnt and (1 shl bitnr)) <> 0
            then
              inc(sum[LEDaddress + bitnr], AddressCount[cnt]) ;
  for cnt := 0 to 14 do
    Levels[cnt] := sum[cnt] / BusCycles ;
  { SYNC, made longer by an RC network }
  if Executed
    then
      Levels[LEDrun] := 1
    else
      Levels[LEDrun] := 0 ;
  FillChar(AddressCount, sizeof(AddressCount), 0) ;
  FillChar(DataCount, sizeof(DataCount), 0) ;
  BusCycles := 0 ;
  Executed := false ;
end;

procedure ResetOSI ;

{ Power on. The 6810 has a pattern of its own, about the same each time.
  There is no reset at power on, the CPU can be anywhere }

var
  cnt     : integer ;
  pattern : longword ;

begin
  pattern := 300 ;
  for cnt := 0 to RAMsize - 1 do
    begin
      pattern := (pattern * 25173 + 13849) and $FFFF ;
      RAM[cnt] := pattern shr 8 ;
    end;
  A := 0 ;
  X := 0 ;
  Y := 0 ;
  SP := $FF ;
  PC := (pattern and $7F) ;
  Processor_Status := Constantbit or Interruptbit ;
  ResetPending := RSTright ;
  NMIPending := false ;
  OutputPage2 := false ;
  OutputPage1 := true ;
end;

end.
