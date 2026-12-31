program ositest;

{ Test of the OSI 300 simulator: the programs of the OSI 300 manual are entered
  and run with the switches, as a user does. Numbers are the pages of the
  manual. Programs with an error in the manual are the corrected ones. }

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX} cthreads, {$ENDIF}
  Interfaces, Classes, SysUtils, Forms, LCLIntf, umainosi300sim, uosi300,
  uboard, u6502cpu, udebugwindow, uwatchbreak, uprofiler, ufileload, ufilesave,
  usymboltable ;

{$R *.res}

var
  pass, fail : integer ;

procedure Check(const name : string ; ok : boolean ; const text : string) ;
begin
  if ok
    then
      inc(pass)
    else
      inc(fail) ;
  writeln(BoolToStr(ok, 'ok    ', 'FAIL  '), name, '  ', text) ;
end;

procedure Move(number : integer ; UpOrRight : boolean) ;
begin
  fOSI300SIM.MoveSwitch(number, UpOrRight) ;
  RunBoard(100) ;
end;

procedure SetAddress(address : integer) ;
var
  cnt : integer ;
begin
  for cnt := 0 to 6 do
    Move(swAddress + cnt, (address and (1 shl cnt)) <> 0) ;
end;

procedure Load(address, data : integer) ;
var
  cnt : integer ;
begin
  SetAddress(address) ;
  for cnt := 0 to 7 do
    Move(swData + cnt, (data and (1 shl cnt)) <> 0) ;
  Move(swLOAD, false) ;
  Move(swLOAD, true) ;
end;

function Look(address : integer) : integer ;

{ read memory with the LEDs }

var
  levels : TLedLevels ;
  cnt    : integer ;
begin
  SetAddress(address) ;
  GetLeds(levels) ;
  RunBoard(100) ;
  GetLeds(levels) ;
  Look := 0 ;
  for cnt := 0 to 7 do
    if levels[LEDdata + cnt] > 0.5
      then
        Look := Look or (1 shl cnt) ;
end;

procedure LoadProgram(address : integer ; const hex : string) ;
var
  cnt : integer ;
begin
  for cnt := 0 to length(hex) div 2 - 1 do
    Load(address + cnt, StrToInt('$' + copy(hex, cnt * 2 + 1, 2))) ;
end;

procedure Start(address : integer) ;
begin
  Load($7C, address) ;
  Load($7D, 0) ;
  Move(swRST, true) ;
  Move(swRUN, true) ;
  Move(swRST, false) ;
end;

procedure Halt ;
begin
  Move(swRST, true) ;
  Move(swRUN, false) ;
  Move(swRST, false) ;
end;

function Run(address : integer) : integer ;
begin
  Start(address) ;
  RunBoard(20000) ;
  Halt ;
  Run := Look(0) ;
end;

procedure Expect(const name : string ; value, wanted : integer) ;
begin
  Check(name, value = wanted, inttohex(value, 2) + ' expected ' +
        inttohex(wanted, 2)) ;
end;

function LedPattern : string ;
var
  levels : TLedLevels ;
  cnt    : integer ;
begin
  GetLeds(levels) ;
  RunBoard(30000) ;
  GetLeds(levels) ;
  Result := '' ;
  for cnt := 7 downto 0 do
    if levels[LEDdata + cnt] > 0
      then
        Result := Result + '*'
      else
        Result := Result + '0' ;
  Result := Result + ' ' ;
  for cnt := 6 downto 0 do
    if levels[LEDaddress + cnt] > 0
      then
        Result := Result + '*'
      else
        Result := Result + '0' ;
  if levels[LEDrun] > 0
    then
      Result := Result + ' run' ;
end;

function Period : double ;
var
  pulses, start : int64 ;
begin
  pulses := OutputPulses ;
  start := CycleCount ;
  RunBoard(540000) ;
  Period := (CycleCount - start) / (OutputPulses - pulses) ;
end;

var
  value, cnt, bad, a1, b1 : integer ;
  text   : string ;
  tape   : TStringList ;
  levels : TLedLevels ;
  StartTime, StartCycles : int64 ;

begin
  Application.Initialize ;
  Application.CreateForm(TfOSI300SIM, fOSI300SIM) ;
  Application.CreateForm(TFdebugwindow, Fdebugwindow) ;
  Application.CreateForm(Tffileload, ffileload) ;
  Application.CreateForm(Tffilesave, ffilesave) ;
  Application.CreateForm(TFsymboltable, Fsymboltable) ;
  Application.CreateForm(TFwatchBreak, FwatchBreak) ;
  Application.CreateForm(TFprofiler, Fprofiler) ;
  fOSI300SIM.ClockTimer.Enabled := false ;

  { switches and memory }
  bad := 0 ;
  for cnt := 0 to 127 do
    Load(cnt, (cnt * 7 + 3) and $FF) ;
  for cnt := 0 to 127 do
    if Look(cnt) <> (cnt * 7 + 3) and $FF
      then
        inc(bad) ;
  Expect('2-B  load and read 128 bytes, errors', bad, 0) ;
  Check('     same RAM in all pages', (memory[$FFFC] = memory[$7C]) and
        (memory[$01FF] = memory[$7F]), '') ;
  Load(0, $55) ;
  Move(swROM, true) ;
  Load(0, $AA) ;
  Move(swROM, false) ;
  Expect('     LOAD works with ROM at the right', Look(0), $AA) ;

  { 3-A, 3-B }
  LoadProgram(1, '4C0100') ;
  Start(1) ;
  text := LedPattern ;
  Check('3-A  LEDs of the jump program', text = '0*00**0* 00000** run', text) ;
  value := memory[$30] ;
  Move(swLOAD, false) ;
  Move(swLOAD, true) ;
  Expect('     LOAD does nothing when running', memory[$30], value) ;
  GetLeds(levels) ;
  RunBoard(30000) ;
  GetLeds(levels) ;
  Check('     brightness A0, A1', (abs(levels[LEDaddress] - 2/3) < 0.01) and
        (abs(levels[LEDaddress + 1] - 2/3) < 0.01),
        FormatFloat('0.00', levels[LEDaddress]) + ' ' +
        FormatFloat('0.00', levels[LEDaddress + 1])) ;
  Halt ;
  LoadProgram(4, '4C0400') ;
  Start(4) ;
  text := LedPattern ;
  Check('3-B  LEDs of the second program', text = '0*00**00 0000*** run',
        text) ;
  Halt ;
  text := LedPattern ;
  Check('     run LED off when halted', pos('run', text) = 0, text) ;

  { 5-C }
  LoadProgram(1, 'D818A905690885004C0900') ;
  Load(0, 0) ;
  Move(swROM, true) ;
  Expect('5-C  5 + 8, ROM at the right: not stored', Run(1), 0) ;
  Move(swROM, false) ;
  Expect('5-C  5 + 8', Run(1), $0D) ;
  { 6-B }
  LoadProgram(0, '00A98530034C050085004C0A00') ;
  Expect('6-B  negative number', Run(1), $85) ;
  { 7-B }
  LoadProgram(1, '00D818A9FD6909850070034C0C00E6014C1100') ;
  Expect('7-B  -3 + 9', Run(2), 6) ;
  { 8-B }
  LoadProgram(1, '00D838A909E9078500B0034C0C00E6014C1100') ;
  Expect('8-B  9 - 7', Run(2), 2) ;
  Expect('     no borrow', Look(1), 1) ;
  { 9-B }
  LoadProgram(1, '00F818A95069648500B0034C0C00E6014C1100') ;
  Expect('9-B  50 + 64 decimal', Run(2), $14) ;
  Expect('     carry', Look(1), 1) ;
  { 10-B corrected }
  LoadProgram(1, 'D838A9FDE90149FF85004C0B00') ;
  Expect('10-B -3 to 3', Run(1), 3) ;
  { 11-B }
  LoadProgram(2, '00F818A99969558500A91069988501B0034C1300E6024C1800') ;
  Expect('11-B 1099 + 9855 low', Run(3), $54) ;
  Expect('     high', Look(1), $09) ;
  { 12-B }
  LoadProgram(1, 'A27F9AF838A977E9778500084C0D00') ;
  Expect('12-B 77 - 77', Run(1), 0) ;
  Expect('     status on the stack at 7F', Look($7F) and $CB, $0B) ;
  { 13-C corrected }
  LoadProgram(2, '18F8A27F9AA9078501A00888F00320500085004C1500') ;
  LoadProgram($50, '650188F0034C500060') ;
  Expect('13-C 7 * 8 decimal', Run(2), $56) ;
  { 15-B corrected }
  LoadProgram(1, '05070518D8A900C603F00C46019003186502060' +
                 '24C080085004C1A00') ;
  Expect('15-B 5 * 7', Run(4), 35) ;
  { 16-A corrected }
  for a1 := 3 to 5 do
    begin
      LoadProgram(1, '04D8A900C501F010B007A90F85004C0F00A9F085004C1600' +
                     'A90085004C1D00') ;
      Load(4, a1) ;
      case a1 of
        3 : b1 := $0F ;
        4 : b1 := $00 ;
      else
        b1 := $F0 ;
      end;
      Expect('16-A compare ' + IntToStr(a1) + ' with 4', Run(2), b1) ;
    end;

  { 18-A NMI }
  LoadProgram(0, '00A2799A4C0400') ;
  LoadProgram($10, 'E60040') ;
  Load($7A, $10) ;
  Load($7B, 0) ;
  Start(1) ;
  RunBoard(1000) ;
  for cnt := 1 to 5 do
    begin
      Move(swNMI, true) ;
      RunBoard(1000) ;
      Move(swNMI, false) ;
      RunBoard(1000) ;
    end;
  Halt ;
  Expect('18-A five times NMI', Look(0), 5) ;

  { 19-A output latch }
  LoadProgram(0, 'AD00024C0600AD00014C0000') ;
  Start(0) ;
  Check('19-A square wave', abs(Period - 14) < 0.01,
        FormatFloat('0.00', Period) + ' cycles, expected 14') ;
  Halt ;
  LoadProgram(0, 'AD0002EAEAEAEAEAEAEAEAEAEA4C1000' +
                 'AD0001EAEAEAEAEAEAEAEAEAEA4C0000') ;
  Start(0) ;
  Check('19-A with 10 NOPs', abs(Period - 54) < 0.01,
        FormatFloat('0.00', Period) + ' cycles, expected 54') ;
  Halt ;
  Load(0, 0) ;
  LoadProgram(1, 'AD000248684C0600') ;
  Start(1) ;
  RunBoard(1000) ;
  Check('     stack makes the page 2 pin low', (not OutputPage2) and
        OutputPage1, '') ;
  Halt ;

  { load file and step with the debugger, vectors at FFFC }
  tape := TStringList.Create ;
  tape.Add(';0B0001D818A905690885004C090002F5') ;
  tape.Add(';02FFFC010001FE') ;
  tape.Add(';0000020002') ;
  tape.SaveToFile('add.pap') ;
  tape.Free ;
  for cnt := 0 to 127 do
    memory[cnt] := 0 ;
  StopBoard ;
  ffileload.DialogFileLoad.filename := ExpandFileName('add.pap') ;
  ffileload.blmospaper.checked := true ;
  ffileload.bloadClick(nil) ;
  ffileload.bmemoryClick(nil) ;
  Check('     debugger: papertape loaded', (memory[1] = $D8) and
        (memory[$7C] = 1) and (memory[$0B] = 0), '') ;
  Fdebugwindow.bResetClick(nil) ;
  Expect('     debugger: reset, PC', PC, 1) ;
  for cnt := 1 to 5 do
    Fdebugwindow.bstepinClick(nil) ;
  Expect('     debugger: five steps, PC', PC, 9) ;
  Expect('     debugger: five steps, location 00', memory[0], $0D) ;
  Fdebugwindow.bNMIClick(nil) ;
  Expect('     debugger: NMI, PC', PC, 0) ;
  DeleteFile('add.pap') ;

  { the real clock }
  LoadProgram(1, '4C0100') ;
  Start(1) ;
  StartBoard ;
  fOSI300SIM.ClockTimer.Enabled := true ;
  StartTime := GetTickCount64 ;
  StartCycles := CycleCount ;
  while GetTickCount64 - StartTime < 3000 do
    begin
      Application.ProcessMessages ;
      Sleep(1) ;
    end;
  Check('     clock', abs((CycleCount - StartCycles) / 3000 - 1000) < 30,
        FormatFloat('0', (CycleCount - StartCycles) / 3000) +
        ' KHz, expected 1000') ;
  fOSI300SIM.ClockTimer.Enabled := false ;

  writeln(pass, ' passed, ', fail, ' failed') ;
  if fail > 0
    then
      ExitCode := 1 ;
end.
