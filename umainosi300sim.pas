unit umainosi300sim;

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


{ Main form of the OSI 300 simulator: a photo of the board.
  The switches are moved with the mouse, the LEDs show the buses }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, Dialogs, ExtCtrls,
  StdCtrls, Menus, LCLIntf, uboard ;

const
  version = 'OSI 300 Simulator V0.1 Hans Otten 2026' ;

type

  { TfOSI300SIM }

  TfOSI300SIM = class(TForm)
    MainMenu: TMainMenu;
    MRun: TMenuItem;
    MStop: TMenuItem;
    MDebugger: TMenuItem;
    MHelp: TMenuItem;
    MHelpText: TMenuItem;
    MWebsite: TMenuItem;
    MAbout: TMenuItem;
    BoardBox: TPaintBox;
    StatusPanel: TPanel;
    LState: TLabel;
    LBus: TLabel;
    LOutput: TLabel;
    ClockTimer: TTimer;
    procedure BoardBoxMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure BoardBoxMouseMove(Sender: TObject; Shift: TShiftState;
      X, Y: Integer);
    procedure BoardBoxMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure BoardBoxPaint(Sender: TObject);
    procedure ClockTimerTimer(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormResize(Sender: TObject);
    procedure MAboutClick(Sender: TObject);
    procedure MDebuggerClick(Sender: TObject);
    procedure MHelpTextClick(Sender: TObject);
    procedure MRunClick(Sender: TObject);
    procedure MStopClick(Sender: TObject);
    procedure MWebsiteClick(Sender: TObject);
  private
    FBoard      : TBoard ;
    FOffset     : TPoint ;     { place of the picture in the paintbox }
    FResized    : boolean ;
    FResizeTime : int64 ;
    FHintSwitch : integer ;
    FLastTime   : int64 ;
    FLastLeds,
    FLastStatus : int64 ;
    FLastPulses,
    FLastCycles : int64 ;
    procedure FitBoard ;
    procedure Changed(const r : TRect) ;
    procedure ShowSwitch(number : integer) ;
    procedure ShowLeds ;
    procedure ShowStatus ;
  public
    procedure MoveSwitch(number : integer ; UpOrRight : boolean) ;
    function  SwitchPosition(number : integer) : boolean ;
  end;

var
  fOSI300SIM : TfOSI300SIM ;

  { Stoprunkey: the clock of the board is stopped, the debugger can step }
  Stoprunkey      : boolean ;
  ResetKeyPressed : boolean ;   { for the debugger, not used here }

  procedure StartBoard ;
  procedure StopBoard ;

implementation

{$R *.lfm}

uses
  u6502cpu, udebugwindow, uosi300, uhelp ;

const
  OSI300page = 'http://retro.hansotten.nl/6502-sbc/osi-300-trainer/' ;

  MaxTime = 100 ;   { milliseconds to catch up after a delay }
  LedTime = 30 ;    { milliseconds between two updates of the LEDs }

{ ---- run and stop ---- }

procedure StartBoard ;
begin
  Stoprunkey := false ;
  stoprun := true ;      { of the debugger }
  with fOSI300SIM do
    begin
      FLastTime := GetTickCount64 ;
      MRun.Enabled := false ;
      MStop.Enabled := true ;
      ShowStatus ;
    end;
  if Assigned(Fdebugwindow)
    then
      Fdebugwindow.trun.visible := true ;
end;

procedure StopBoard ;
begin
  Stoprunkey := true ;
  with fOSI300SIM do
    begin
      MRun.Enabled := true ;
      MStop.Enabled := false ;
      ShowStatus ;
    end;
  if Assigned(Fdebugwindow)
    then
      begin
        Fdebugwindow.trun.visible := false ;
        if Fdebugwindow.visible
          then
            Fdebugwindow.brefreshClick(nil) ;
      end;
end;

{ ---- switches ---- }

function TfOSI300SIM.SwitchPosition(number : integer) : boolean ;

{ data and address: up, others: right }

begin
  case number of
    swData .. swData + 7 :
      Result := (DataSwitches and (1 shl (number - swData))) <> 0 ;
    swAddress .. swAddress + 6 :
      Result := (AddressSwitches and (1 shl (number - swAddress))) <> 0 ;
    swRUN  : Result := SwitchRUN ;
    swRST  : Result := SwitchRST ;
    swLOAD : Result := not SwitchLOAD ;
    swNMI  : Result := SwitchNMI ;
    swROM  : Result := SwitchROM ;
  else
    Result := false ;
  end;
end;

procedure TfOSI300SIM.MoveSwitch(number : integer ; UpOrRight : boolean) ;
var
  mask : byte ;
begin
  case number of
    swData .. swData + 7 :
      begin
        mask := 1 shl (number - swData) ;
        if UpOrRight
          then
            DataSwitches := DataSwitches or mask
          else
            DataSwitches := DataSwitches and (not mask) ;
      end;
    swAddress .. swAddress + 6 :
      begin
        mask := 1 shl (number - swAddress) ;
        if UpOrRight
          then
            AddressSwitches := AddressSwitches or mask
          else
            AddressSwitches := AddressSwitches and (not mask) ;
      end;
    swRUN  : SwitchRUN := UpOrRight ;
    swRST  : SetRST(UpOrRight) ;
    swLOAD : begin
               SwitchLOAD := not UpOrRight ;
               { load at once, a short click is enough }
               if SwitchLOAD and (not SwitchRUN)
                 then
                   memory[AddressSwitches] := DataSwitches ;
             end;
    swNMI  : SetNMI(UpOrRight) ;
    swROM  : SwitchROM := UpOrRight ;
  end;
  ShowSwitch(number) ;
  ShowStatus ;
end;

procedure TfOSI300SIM.ShowSwitch(number : integer) ;
begin
  Changed(FBoard.SetSwitch(number, SwitchPosition(number))) ;
end;

procedure TfOSI300SIM.BoardBoxMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  number : integer ;
begin
  if Button <> mbLeft
    then
      exit ;
  number := FBoard.SwitchAt(X - FOffset.X, Y - FOffset.Y) ;
  if number = NoSwitch
    then
      exit ;
  if number = swLOAD
    then
      { to the left as long as the mouse button is down }
      MoveSwitch(swLOAD, false)
    else
      MoveSwitch(number, not SwitchPosition(number)) ;
end;

procedure TfOSI300SIM.BoardBoxMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbLeft) and SwitchLOAD
    then
      MoveSwitch(swLOAD, true) ;
end;

procedure TfOSI300SIM.BoardBoxMouseMove(Sender: TObject; Shift: TShiftState;
  X, Y: Integer);
var
  number : integer ;
begin
  number := FBoard.SwitchAt(X - FOffset.X, Y - FOffset.Y) ;
  if number = FHintSwitch
    then
      exit ;
  FHintSwitch := number ;
  Application.CancelHint ;
  if number = NoSwitch
    then
      BoardBox.Cursor := crDefault
    else
      BoardBox.Cursor := crHandPoint ;
  case number of
    swData .. swData + 7 :
      BoardBox.Hint := 'Data switch D' + IntToStr(number - swData) +
                       ': up is 1, down is 0' ;
    swAddress .. swAddress + 6 :
      BoardBox.Hint := 'Address switch A' + IntToStr(number - swAddress) +
                       ': up is 1, down is 0' ;
    swRUN  : BoardBox.Hint := 'RUN: left is halt, right is run' ;
    swRST  : BoardBox.Hint := 'RST: right is reset, left is normal' ;
    swLOAD : BoardBox.Hint := 'LOAD: click to store the data switches' +
                              ' in memory (RUN at the left)' ;
    swNMI  : BoardBox.Hint := 'NMI: from left to right is an interrupt' ;
    swROM  : BoardBox.Hint := 'ROM: right is write protect, left is normal' ;
  else
    BoardBox.Hint := '' ;
  end;
end;

{ ---- picture ---- }

procedure TfOSI300SIM.FitBoard ;

{ as large as possible in the form, with the proportions of the photo }

var
  w, h : integer ;

begin
  w := BoardBox.Width ;
  h := int64(w) * FBoard.PhotoHeight div FBoard.PhotoWidth ;
  if h > BoardBox.Height
    then
      begin
        h := BoardBox.Height ;
        w := int64(h) * FBoard.PhotoWidth div FBoard.PhotoHeight ;
      end;
  if (w < 1) or (h < 1)
    then
      exit ;
  if (w <> FBoard.Bitmap.Width) or (h <> FBoard.Bitmap.Height)
    then
      FBoard.SetSize(w, h) ;
  FOffset := Point((BoardBox.Width - w) div 2, (BoardBox.Height - h) div 2) ;
  BoardBox.Invalidate ;
end;

procedure TfOSI300SIM.Changed(const r : TRect) ;
var
  part : TRect ;
begin
  if (r.Right <= r.Left) or FResized or (not HandleAllocated)
    then
      exit ;
  part := r ;
  Types.OffsetRect(part, FOffset.X + BoardBox.Left, FOffset.Y + BoardBox.Top) ;
  LCLIntf.InvalidateRect(Handle, @part, false) ;
end;

procedure TfOSI300SIM.BoardBoxPaint(Sender: TObject);
begin
  with BoardBox.Canvas do
    begin
      if (FOffset.X > 0) or (FOffset.Y > 0) or FResized
        then
          begin
            Brush.Color := clBlack ;
            FillRect(0, 0, BoardBox.Width, BoardBox.Height) ;
          end;
      Draw(FOffset.X, FOffset.Y, FBoard.Bitmap) ;
    end;
end;

procedure TfOSI300SIM.FormResize(Sender: TObject);
begin
  { the picture follows when the size does not change anymore }
  FResized := true ;
  FResizeTime := GetTickCount64 ;
end;

procedure TfOSI300SIM.ShowLeds ;
var
  levels : TLedLevels ;
  cnt    : integer ;
begin
  GetLeds(levels) ;
  for cnt := 0 to LastLED do
    Changed(FBoard.SetLed(cnt, levels[cnt])) ;
end;

procedure TfOSI300SIM.ShowStatus ;

{ what the board does, the buses and the output pins }

  procedure SetText(TextLabel : TLabel ; const text : string) ;
  begin
    if TextLabel.Caption <> text
      then
        TextLabel.Caption := text ;
  end;

const
  HighLow : array[boolean] of string = ('low', 'high') ;

var
  BusAddress, BusData : byte ;
  pulses, passed      : int64 ;

begin
  if Stoprunkey
    then
      SetText(LState, 'Stopped, use Run in the menu')
  else if SwitchRST
    then
      SetText(LState, 'Reset')
  else if SwitchRUN
    then
      SetText(LState, 'Running, ' + FormatFloat('0.###', ClockKHz / 1000) + ' MHz')
    else
      SetText(LState, 'Halted') ;
  if CPUactive and (not Stoprunkey)
    then
      SetText(LBus, 'Address  -    Data  - ')
    else
      begin
        BusAddress := 0 ;
        BusData := 0 ;
        ShowBus(BusAddress, BusData) ;
        SetText(LBus, 'Address ' + inttohex(BusAddress, 2) +
                    '   Data ' + inttohex(BusData, 2)) ;
      end;
  passed := CycleCount - FLastCycles ;
  pulses := OutputPulses - FLastPulses ;
  FLastCycles := CycleCount ;
  FLastPulses := OutputPulses ;
  if (pulses > 1) and (passed > 0) and (not Stoprunkey)
    then
      SetText(LOutput, 'Output ' + FormatFloat('0', pulses * 1000.0 *
                              ClockKHz / passed) + ' Hz')
    else
      SetText(LOutput, 'Output: page 2 pin ' + HighLow[OutputPage2] +
                  ', page 1 pin ' + HighLow[OutputPage1]) ;
end;

{ ---- the clock ---- }

procedure TfOSI300SIM.ClockTimerTimer(Sender: TObject);
var
  now, passed : int64 ;
begin
  now := GetTickCount64 ;
  passed := now - FLastTime ;
  FLastTime := now ;
  if not Stoprunkey
    then
      begin
        if passed > MaxTime
          then
            passed := MaxTime ;
        if passed > 0
          then
            RunBoard(passed * ClockKHz) ;
      end;
  if FResized and (now - FResizeTime > 150)
    then
      begin
        FResized := false ;
        FitBoard ;
      end;
  if now - FLastLeds >= LedTime
    then
      begin
        FLastLeds := now ;
        ShowLeds ;
      end;
  if now - FLastStatus > 250
    then
      begin
        FLastStatus := now ;
        ShowStatus ;
      end;
end;

{ ---- form ---- }

procedure TfOSI300SIM.FormCreate(Sender: TObject);
var
  cnt  : integer ;
  area : TRect ;
  w, h : integer ;
begin
  caption := version ;
  DoubleBuffered := true ;
  FHintSwitch := NoSwitch ;
  FBoard := TBoard.Create ;
  { the switches as in the manual: halted, all data and address down }
  DataSwitches := 0 ;
  AddressSwitches := 0 ;
  SwitchRUN := false ;
  SwitchLOAD := false ;
  SwitchROM := false ;
  ResetKeyPressed := false ;
  ResetOSI ;
  for cnt := 0 to LastSwitch do
    FBoard.SetSwitch(cnt, SwitchPosition(cnt)) ;
  { size of the form, fits on the screen }
  area := Screen.WorkAreaRect ;
  h := (area.Bottom - area.Top) * 80 div 100 ;
  if h > 1000
    then
      h := 1000 ;
  w := int64(h) * FBoard.PhotoWidth div FBoard.PhotoHeight ;
  if w > (area.Right - area.Left) * 95 div 100
    then
      begin
        w := (area.Right - area.Left) * 95 div 100 ;
        h := int64(w) * FBoard.PhotoHeight div FBoard.PhotoWidth ;
      end;
  Top := area.Top + 10 ;
  ClientWidth := w ;
  ClientHeight := h + StatusPanel.Height ;
  FitBoard ;
  FResized := true ;
  FResizeTime := GetTickCount64 ;
  { power on, the board works at once }
  StartBoard ;
  ClockTimer.Enabled := true ;
end;

procedure TfOSI300SIM.FormClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  ClockTimer.Enabled := false ;
  Stoprunkey := true ;
  stoprun := true ;
  CloseAction := caFree ;
end;

procedure TfOSI300SIM.FormDestroy(Sender: TObject);
begin
  FBoard.Free ;
end;

{ ---- menu ---- }

procedure TfOSI300SIM.MRunClick(Sender: TObject);
begin
  StartBoard ;
end;

procedure TfOSI300SIM.MStopClick(Sender: TObject);
begin
  StopBoard ;
end;

procedure TfOSI300SIM.MDebuggerClick(Sender: TObject);
begin
  Fdebugwindow.visible := true ;
  Fdebugwindow.trun.visible := not Stoprunkey ;
  Fdebugwindow.brefreshClick(nil) ;
  Fdebugwindow.BringToFront ;
end;

procedure TfOSI300SIM.MHelpTextClick(Sender: TObject);
begin
  ShowHelpWindow ;
end;

procedure TfOSI300SIM.MWebsiteClick(Sender: TObject);
begin
  OpenURL(OSI300page) ;
end;

procedure TfOSI300SIM.MAboutClick(Sender: TObject);
begin
  ShowMessage(version + LineEnding + LineEnding +
              'Simulator of the Ohio Scientific Model 300 Computer Trainer' +
              LineEnding + 'Photo of the OSI 300: Commodore Z, 2025') ;
end;

end.
