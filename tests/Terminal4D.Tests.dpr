program Terminal4D.Tests;

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  Terminal4D.Testing.AllocationCounter in 'Terminal4D.Testing.AllocationCounter.pas',
  Terminal4D.Testing.WriteWatch in 'Terminal4D.Testing.WriteWatch.pas',
  Terminal4D.Testing.WriteWatch.Tests in 'Terminal4D.Testing.WriteWatch.Tests.pas',
  Terminal4D.Core.Defines in '..\src\Terminal4D.Core.Defines.pas',
  Terminal4D.Core.CharWidth in '..\src\Terminal4D.Core.CharWidth.pas',
  Terminal4D.Core.CharWidth.Tests in 'Terminal4D.Core.CharWidth.Tests.pas',
  Terminal4D.Core.ScreenBuffer in '..\src\Terminal4D.Core.ScreenBuffer.pas',
  Terminal4D.Core.ScreenBuffer.Tests in 'Terminal4D.Core.ScreenBuffer.Tests.pas',
  Terminal4D.Core.Emulator in '..\src\Terminal4D.Core.Emulator.pas',
  Terminal4D.Core.Emulator.Tests in 'Terminal4D.Core.Emulator.Tests.pas',
  Terminal4D.Core.Parser in '..\src\Terminal4D.Core.Parser.pas',
  Terminal4D.Core.Parser.Tests in 'Terminal4D.Core.Parser.Tests.pas',
  Terminal4D.ConPty in '..\src\Terminal4D.ConPty.pas',
  Terminal4D.ConPty.Tests in 'Terminal4D.ConPty.Tests.pas',
  Terminal4D.Core.Utf8Decoder in '..\src\Terminal4D.Core.Utf8Decoder.pas',
  Terminal4D.Core.Utf8Decoder.Tests in 'Terminal4D.Core.Utf8Decoder.Tests.pas',
  Terminal4D.Core.SessionToken in '..\src\Terminal4D.Core.SessionToken.pas',
  Terminal4D.Core.OutputBacklog in '..\src\Terminal4D.Core.OutputBacklog.pas',
  Terminal4D.Core.OutputBacklog.Tests in 'Terminal4D.Core.OutputBacklog.Tests.pas',
  Terminal4D.Core.Environment in '..\src\Terminal4D.Core.Environment.pas',
  Terminal4D.Core.Environment.Tests in 'Terminal4D.Core.Environment.Tests.pas',
  Terminal4D.Vcl.Palette in '..\src\Terminal4D.Vcl.Palette.pas',
  Terminal4D.Vcl.Palette.Tests in 'Terminal4D.Vcl.Palette.Tests.pas',
  Terminal4D.Vcl.KeyMap in '..\src\Terminal4D.Vcl.KeyMap.pas',
  Terminal4D.Vcl.KeyMap.Tests in 'Terminal4D.Vcl.KeyMap.Tests.pas',
  Terminal4D.Vcl.TerminalControl in '..\src\Terminal4D.Vcl.TerminalControl.pas',
  Terminal4D.Vcl.TerminalControl.Tests in 'Terminal4D.Vcl.TerminalControl.Tests.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;

begin
  try
    TDUnitX.CheckCommandLine;
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));

    Results := Runner.Execute;
    if not Results.AllPassed then
      System.ExitCode := EXIT_ERRORS;

    var ShouldPause := (TDUnitX.Options.ExitBehavior = TDUnitXExitBehavior.Pause);
    if ShouldPause then
    begin
      System.Write('Done.. press <Enter> key to quit.');
      System.Readln;
    end;
  except
    on E: Exception do
    begin
      System.Writeln(E.ClassName, ': ', E.Message);
      System.ExitCode := EXIT_ERRORS;
    end;
  end;
end.
