unit uboard;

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


{ Picture of the OSI 300 with moving switches and LEDs

  Everything comes from one photo of a real OSI 300, in the resources.
  The other position of a switch is made by mirroring the slot of the switch
  in the photo. The LEDs are painted over the photo.
  All positions are pixels of the photo, the picture is scaled to any size.
}

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics, GraphType, LCLType, IntfGraphics, FPImage,
  FPReadJPEG, uosi300 ;

const
  { switches: 0 - 7 data, 8 - 14 address, then the control switches }
  swData    = 0 ;
  swAddress = 8 ;
  swRUN     = 15 ;
  swRST     = 16 ;
  swLOAD    = 17 ;
  swNMI     = 18 ;
  swROM     = 19 ;
  LastSwitch = 19 ;
  NoSwitch   = -1 ;

  LastLED    = 15 ;
  LedSteps   = 40 ;

type
  TPixels = array of longword ;

  { TBoard }

  TBoard = class
  private
    FPhotoWidth,
    FPhotoHeight : integer ;
    FPhoto,                          { photo, as it is }
    FMirrored,                       { photo, all switches in other position }
    FScaled,
    FScaledMirrored : TPixels ;      { the same in the size of the screen }
    FWidth,
    FHeight      : integer ;
    FBitmap      : TBitmap ;
    FMoved       : array[0 .. LastSwitch] of boolean ;
    FLed         : array[0 .. LastLED] of integer ;
    procedure LoadPhoto ;
    procedure MakeMirrored ;
    procedure ScaleDown(const source : TPixels ; var dest : TPixels) ;
    function  ScaleRect(const r : TRect) : TRect ;
    procedure Paint(const r : TRect) ;
    procedure PaintLed(number : integer) ;
    function  LedRect(number : integer) : TRect ;
  public
    constructor Create ;
    destructor Destroy ; override ;
    { new size, everything is painted }
    procedure SetSize(NewWidth, NewHeight : integer) ;
    { up is the high position of data and address switches,
      for the control switches the right position.
      Returns the part of the bitmap that has been changed }
    function  SetSwitch(number : integer ; UpOrRight : boolean) : TRect ;
    { brightness 0 .. 1, returns an empty rectangle if not changed }
    function  SetLed(number : integer ; level : single) : TRect ;
    function  SwitchAt(x, y : integer) : integer ;
    property  Bitmap : TBitmap read FBitmap ;
    property  PhotoWidth : integer read FPhotoWidth ;
    property  PhotoHeight : integer read FPhotoHeight ;
  end;

implementation

type
  TPlace = record
    x1, y1, x2, y2 : integer ;
  end;

  TLedPlace = record
    x, y : integer ;
  end;

const
  { slot of the switch with the knob }
  Slots : array[0 .. LastSwitch] of TPlace = (
    { D0 .. D7 }
    (x1: 1104; y1: 1684; x2: 1160; y2: 1809),
    (x1:  988; y1: 1688; x2: 1045; y2: 1813),
    (x1:  864; y1: 1688; x2:  920; y2: 1813),
    (x1:  740; y1: 1689; x2:  797; y2: 1814),
    (x1:  545; y1: 1689; x2:  601; y2: 1816),
    (x1:  423; y1: 1689; x2:  482; y2: 1816),
    (x1:  302; y1: 1689; x2:  361; y2: 1816),
    (x1:  180; y1: 1689; x2:  238; y2: 1816),
    { A0 .. A6 }
    (x1: 2327; y1: 1685; x2: 2388; y2: 1808),
    (x1: 2208; y1: 1684; x2: 2270; y2: 1807),
    (x1: 2088; y1: 1684; x2: 2148; y2: 1808),
    (x1: 1966; y1: 1684; x2: 2024; y2: 1808),
    (x1: 1762; y1: 1685; x2: 1822; y2: 1808),
    (x1: 1646; y1: 1687; x2: 1701; y2: 1812),
    (x1: 1524; y1: 1688; x2: 1578; y2: 1812),
    { RUN RST LOAD NMI ROM }
    (x1: 2220; y1:  256; x2: 2353; y2:  316),
    (x1: 2220; y1:  427; x2: 2353; y2:  484),
    (x1: 2220; y1:  595; x2: 2356; y2:  652),
    (x1: 1863; y1:  604; x2: 1986; y2:  658),
    (x1: 1447; y1:  596; x2: 1570; y2:  654)) ;

  { true: in the photo the switch is up or at the right }
  InPhoto : array[0 .. LastSwitch] of boolean = (
    false, false, false, false, false, false, false, false,
    false, false, false, false, false, false, false,
    true, true, true, false, false) ;

  LedPlaces : array[0 .. LastLED] of TLedPlace = (
    { D0 .. D7 }
    (x: 1146; y: 1470), (x: 1026; y: 1472), (x:  902; y: 1474),
    (x:  779; y: 1474), (x:  590; y: 1471), (x:  469; y: 1474),
    (x:  348; y: 1473), (x:  229; y: 1474),
    { A0 .. A6 }
    (x: 2347; y: 1466), (x: 2232; y: 1467), (x: 2108; y: 1468),
    (x: 1988; y: 1470), (x: 1799; y: 1471), (x: 1671; y: 1471),
    (x: 1555; y: 1472),
    { run }
    (x: 2084; y:  237)) ;

  LedRadius = 27 ;
  GlowRadius = 62 ;

function MakePixel(r, g, b : integer) : longword ; inline ;
begin
  MakePixel := (r shl 16) or (g shl 8) or b ;
end;

{ TBoard }

constructor TBoard.Create ;
var
  cnt : integer ;
begin
  inherited Create ;
  FBitmap := TBitmap.Create ;
  for cnt := 0 to LastSwitch do
    FMoved[cnt] := false ;
  for cnt := 0 to LastLED do
    FLed[cnt] := 0 ;
  LoadPhoto ;
  MakeMirrored ;
end;

destructor TBoard.Destroy ;
begin
  FBitmap.Free ;
  inherited Destroy ;
end;

procedure TBoard.LoadPhoto ;
var
  stream : TResourceStream ;
  reader : TFPReaderJPEG ;
  image  : TFPCompactImgRGB8Bit ;
  col, row, position : integer ;
  color  : TFPColor ;
begin
  stream := TResourceStream.Create(HInstance, 'BOARD', RT_RCDATA) ;
  reader := TFPReaderJPEG.Create ;
  image := TFPCompactImgRGB8Bit.Create(0, 0) ;
  try
    image.LoadFromStream(stream, reader) ;
    FPhotoWidth := image.Width ;
    FPhotoHeight := image.Height ;
    SetLength(FPhoto, FPhotoWidth * FPhotoHeight) ;
    position := 0 ;
    for row := 0 to FPhotoHeight - 1 do
      for col := 0 to FPhotoWidth - 1 do
        begin
          color := image.Colors[col, row] ;
          FPhoto[position] := MakePixel(color.Red shr 8, color.Green shr 8,
                                        color.Blue shr 8) ;
          inc(position) ;
        end;
  finally
    image.Free ;
    reader.Free ;
    stream.Free ;
  end;
end;

procedure TBoard.MakeMirrored ;
var
  number, col, row, fromcol, fromrow : integer ;
begin
  FMirrored := copy(FPhoto, 0, length(FPhoto)) ;
  for number := 0 to LastSwitch do
    with Slots[number] do
      for row := y1 to y2 - 1 do
        for col := x1 to x2 - 1 do
          begin
            fromcol := col ;
            fromrow := row ;
            if number < swRUN
              then
                fromrow := y1 + y2 - 1 - row
              else
                fromcol := x1 + x2 - 1 - col ;
            FMirrored[row * FPhotoWidth + col] :=
              FPhoto[fromrow * FPhotoWidth + fromcol] ;
          end;
end;

procedure TBoard.ScaleDown(const source : TPixels ; var dest : TPixels) ;

{ each pixel is the average of the part of the photo that it covers }

var
  col, row, x, y, xa, xb, ya, yb, count, r, g, b : integer ;
  pixel : longword ;

begin
  SetLength(dest, FWidth * FHeight) ;
  for row := 0 to FHeight - 1 do
    begin
      ya := int64(row) * FPhotoHeight div FHeight ;
      yb := int64(row + 1) * FPhotoHeight div FHeight ;
      if yb <= ya
        then
          yb := ya + 1 ;
      for col := 0 to FWidth - 1 do
        begin
          xa := int64(col) * FPhotoWidth div FWidth ;
          xb := int64(col + 1) * FPhotoWidth div FWidth ;
          if xb <= xa
            then
              xb := xa + 1 ;
          r := 0 ;
          g := 0 ;
          b := 0 ;
          for y := ya to yb - 1 do
            for x := xa to xb - 1 do
              begin
                pixel := source[y * FPhotoWidth + x] ;
                r := r + integer((pixel shr 16) and $FF) ;
                g := g + integer((pixel shr 8) and $FF) ;
                b := b + integer(pixel and $FF) ;
              end;
          count := (yb - ya) * (xb - xa) ;
          dest[row * FWidth + col] := MakePixel(r div count, g div count,
                                                b div count) ;
        end;
    end;
end;

function TBoard.ScaleRect(const r : TRect) : TRect ;
begin
  Result.Left   := r.Left * FWidth div FPhotoWidth - 1 ;
  Result.Top    := r.Top * FHeight div FPhotoHeight - 1 ;
  Result.Right  := r.Right * FWidth div FPhotoWidth + 2 ;
  Result.Bottom := r.Bottom * FHeight div FPhotoHeight + 2 ;
  if Result.Left < 0
    then
      Result.Left := 0 ;
  if Result.Top < 0
    then
      Result.Top := 0 ;
  if Result.Right > FWidth
    then
      Result.Right := FWidth ;
  if Result.Bottom > FHeight
    then
      Result.Bottom := FHeight ;
end;

function TBoard.LedRect(number : integer) : TRect ;
begin
  with LedPlaces[number] do
    LedRect := ScaleRect(Rect(x - GlowRadius, y - GlowRadius,
                              x + GlowRadius, y + GlowRadius)) ;
end;

procedure TBoard.Paint(const r : TRect) ;

{ paint a part of the photo with switches and LEDs in the bitmap }

var
  part       : TLazIntfImage ;
  description : TRawImageDescription ;
  small      : TBitmap ;
  line       : PLongWord ;
  pixels     : TPixels ;
  col, row, w, h, number : integer ;
  slot, both : TRect ;
  red, green, blue : integer ;
  level, distance, light, scale, fx, fy : double ;
  glow       : TRect ;
  pixel      : longword ;

  procedure Mix(target, part : double ; var value : integer) ; inline ;
  begin
    value := round(value + (target - value) * part) ;
  end;

begin
  w := r.Right - r.Left ;
  h := r.Bottom - r.Top ;
  if (w <= 0) or (h <= 0)
    then
      exit ;
  SetLength(pixels, w * h) ;
  for row := 0 to h - 1 do
    move(FScaled[(r.Top + row) * FWidth + r.Left], pixels[row * w], w * 4) ;
  { switches in the other position }
  for number := 0 to LastSwitch do
    if FMoved[number]
      then
        begin
          with Slots[number] do
            slot := ScaleRect(Rect(x1, y1, x2, y2)) ;
          both := Rect(0, 0, 0, 0) ;
          if IntersectRect(both, slot, r)
            then
              for row := both.Top to both.Bottom - 1 do
                move(FScaledMirrored[row * FWidth + both.Left],
                     pixels[(row - r.Top) * w + both.Left - r.Left],
                     (both.Right - both.Left) * 4) ;
        end;
  { LEDs }
  scale := FPhotoWidth / FWidth ;
  for number := 0 to LastLED do
    if FLed[number] > 0
      then
        begin
          glow := LedRect(number) ;
          both := Rect(0, 0, 0, 0) ;
          if IntersectRect(both, glow, r)
            then
              begin
                level := FLed[number] / LedSteps ;
                for row := both.Top to both.Bottom - 1 do
                  for col := both.Left to both.Right - 1 do
                    begin
                      fx := (col + 0.5) * scale - LedPlaces[number].x ;
                      fy := (row + 0.5) * scale - LedPlaces[number].y ;
                      distance := sqrt(fx * fx + fy * fy) / LedRadius ;
                      pixel := pixels[(row - r.Top) * w + col - r.Left] ;
                      red   := (pixel shr 16) and $FF ;
                      green := (pixel shr 8) and $FF ;
                      blue  := pixel and $FF ;
                      if distance <= 1
                        then
                          begin
                            { the LED itself, nearly white in the middle }
                            light := 1 - distance ;
                            light := light * light ;
                            Mix(255, 0.95 * level, red) ;
                            Mix(40 + 190 * light, 0.85 * level, green) ;
                            Mix(28 + 150 * light, 0.85 * level, blue) ;
                          end
                        else
                          begin
                            { light on the board }
                            light := (GlowRadius / LedRadius - distance) /
                                     (GlowRadius / LedRadius - 1) ;
                            if light > 0
                              then
                                begin
                                  light := 0.6 * light * light * level ;
                                  Mix(255, light, red) ;
                                  Mix(50, light * 0.6, green) ;
                                  Mix(35, light * 0.6, blue) ;
                                end;
                          end;
                      pixels[(row - r.Top) * w + col - r.Left] :=
                        MakePixel(red, green, blue) ;
                    end;
              end;
        end;
  { to the bitmap }
  part := TLazIntfImage.Create(0, 0) ;
  small := TBitmap.Create ;
  try
    description.Init_BPP32_B8G8R8_BIO_TTB(w, h) ;
    part.DataDescription := description ;
    for row := 0 to h - 1 do
      begin
        line := PLongWord(part.GetDataLineStart(row)) ;
        for col := 0 to w - 1 do
          line[col] := NtoLE(pixels[row * w + col]) ;
      end;
    small.LoadFromIntfImage(part) ;
    FBitmap.Canvas.Draw(r.Left, r.Top, small) ;
  finally
    small.Free ;
    part.Free ;
  end;
end;

procedure TBoard.PaintLed(number : integer) ;
begin
  Paint(LedRect(number)) ;
end;

procedure TBoard.SetSize(NewWidth, NewHeight : integer) ;
begin
  if (NewWidth < 1) or (NewHeight < 1)
    then
      exit ;
  FWidth := NewWidth ;
  FHeight := NewHeight ;
  ScaleDown(FPhoto, FScaled) ;
  ScaleDown(FMirrored, FScaledMirrored) ;
  FBitmap.SetSize(FWidth, FHeight) ;
  Paint(Rect(0, 0, FWidth, FHeight)) ;
end;

function TBoard.SetSwitch(number : integer ; UpOrRight : boolean) : TRect ;
begin
  FMoved[number] := UpOrRight <> InPhoto[number] ;
  with Slots[number] do
    Result := ScaleRect(Rect(x1, y1, x2, y2)) ;
  if FWidth > 0
    then
      Paint(Result) ;
end;

function TBoard.SetLed(number : integer ; level : single) : TRect ;
var
  step : integer ;
begin
  Result := Rect(0, 0, 0, 0) ;
  { the eye sees a LED that is on half of the time as nearly full on }
  if level <= 0
    then
      step := 0
    else
      step := round(LedSteps * exp(0.5 * ln(level))) ;
  if step = FLed[number]
    then
      exit ;
  FLed[number] := step ;
  Result := LedRect(number) ;
  if FWidth > 0
    then
      PaintLed(number) ;
end;

function TBoard.SwitchAt(x, y : integer) : integer ;

{ the metal of the switch belongs to it }

var
  number, px, py : integer ;

begin
  SwitchAt := NoSwitch ;
  if FWidth = 0
    then
      exit ;
  px := x * FPhotoWidth div FWidth ;
  py := y * FPhotoHeight div FHeight ;
  for number := 0 to LastSwitch do
    with Slots[number] do
      if number < swRUN
        then
          begin
            if (px >= x1 - 22) and (px < x2 + 22) and
               (py >= y1 - 105) and (py < y2 + 105)
              then
                SwitchAt := number ;
          end
        else
          begin
            if (px >= x1 - 100) and (px < x2 + 100) and
               (py >= y1 - 25) and (py < y2 + 30)
              then
                SwitchAt := number ;
          end;
end;

end.
