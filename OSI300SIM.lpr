program OSI300SIM;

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


{ OSI 300 Simulator change log

V0.1 December 2026 First version, based upon the KIM-1 and SYM-1 simulators

  Shared with the other simulators. OSI300SIM, defined in the project
  options, selects the OSI 300 units in the uses clause:
    u6502cpu, udebugwindow, udisassemble6502, ufileload, ufilesave,
    loadhexformats, savehexformats, ufillmemory, uhexsearch,
    umovecopymemory, uprofiler, usymboltable, uwatchbreak
  Only for the OSI 300:
    uosi300, uboard, umainosi300sim, uhelp
}

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Interfaces, // this includes the LCL widgetset
  Forms,
  { you can add units after this }
  umainosi300sim, u6502cpu, udebugwindow, udisassemble6502, uosi300, uboard,
  uhelp, ufileload, ufilesave, savehexformats, loadhexformats, usymboltable,
  uwatchbreak, uprofiler, uhexSearch, umovecopymemory, ufillmemory;

{$R *.res}

begin
  RequireDerivedFormResource:=True;
  Application.Scaled:=True;
  Application.Initialize;
  Application.CreateForm(TfOSI300SIM, fOSI300SIM);
  Application.CreateForm(TFdebugwindow, Fdebugwindow);
  Application.CreateForm(Tffileload, ffileload);
  Application.CreateForm(Tffilesave, ffilesave);
  Application.CreateForm(TFsymboltable, Fsymboltable);
  Application.CreateForm(TFwatchBreak, FwatchBreak);
  Application.CreateForm(TFprofiler, Fprofiler);
  Application.CreateForm(TFHexSearch, FHexSearch);
  Application.CreateForm(TFMoveCopyMemory, FMoveCopyMemory);
  Application.CreateForm(TFFillmemory, FFillmemory);
  Application.Run;
end.
