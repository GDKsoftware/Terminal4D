unit Terminal4D.ConPty.Tests;

interface

uses
  DUnitX.TestFramework,
  Terminal4D.ConPty;

type
  // These tests validate the ConPTY plumbing (process spawn, command line,
  // pipe, reader thread, lifecycle and cleanup) that can be observed from a
  // console-hosted test runner. Full VT round-trip rendering of a child's
  // output requires a console-less (GUI) host, because a child console
  // process inherits its parent's console instead of the pseudo console when
  // the parent has one. That path is exercised by the demo application.
  [TestFixture]
  [Category('Integration')]
  TTermConPtyTests = class
  private const
    MissingExecutable = 'terminal4d-missing-executable.exe';
    ProbeVariable     = 'TERMINAL4D_ENV_PROBE';

  private
    function RunAndCapture(const ConPty: TTermConPty; const CommandFormat: string): string;

  public
    [Test]
    procedure IsAvailable_OnWindows_ReturnsTrue;

    [Test]
    procedure Start_SpawnsChildThatExecutesCommand;

    [Test]
    procedure Start_ReaderReceivesPseudoConsoleInitialization;

    [Test]
    procedure Stop_AfterStart_ClearsRunningState;

    [Test]
    procedure Start_WithMissingExecutable_ReleasesHandlesOnFree;

    [Test]
    procedure Start_AfterFailedStart_ReleasesHandles;

    [Test]
    procedure Start_WithEnvironment_ChildSeesVariable;

    [Test]
    procedure Start_WithEmptyEnvironmentValue_ChildMissesInheritedVariable;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Diagnostics,
  System.IOUtils,
  Winapi.Windows;

type
  TConPtyHarness = class
  private
    FLock: TCriticalSection;
    FOutput: TBytes;

    procedure AppendData(const Data: TBytes);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Attach(const ConPty: TTermConPty);
    function WaitForBytes(const Minimum: Integer; const TimeoutMs: Integer): Boolean;
  end;

constructor TConPtyHarness.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
end;

destructor TConPtyHarness.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TConPtyHarness.Attach(const ConPty: TTermConPty);
begin
  ConPty.OnData := procedure(const Data: TBytes)
    begin
      AppendData(Data);
    end;
end;

procedure TConPtyHarness.AppendData(const Data: TBytes);
begin
  FLock.Enter;
  try
    FOutput := FOutput + Data;
  finally
    FLock.Leave;
  end;
end;

function TConPtyHarness.WaitForBytes(const Minimum: Integer; const TimeoutMs: Integer): Boolean;
begin
  var Elapsed := TStopwatch.StartNew;
  while Elapsed.ElapsedMilliseconds < TimeoutMs do
  begin
    FLock.Enter;
    try
      if Length(FOutput) >= Minimum then
        Exit(True);
    finally
      FLock.Leave;
    end;
    Sleep(50);
  end;
  Result := False;
end;

procedure TTermConPtyTests.IsAvailable_OnWindows_ReturnsTrue;
begin
  Assert.IsTrue(TTermConPty.IsAvailable, 'ConPTY should be available on supported Windows');
end;

procedure TTermConPtyTests.Start_SpawnsChildThatExecutesCommand;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  var Probe := TPath.Combine(TPath.GetTempPath, 'terminal4d_probe.txt');
  if TFile.Exists(Probe) then
    TFile.Delete(Probe);

  var ConPty := TTermConPty.Create;
  try
    ConPty.Start(Format('cmd.exe /c echo TERMINAL4D_OK> "%s"', [Probe]), 80, 25);
    Sleep(2000);
  finally
    ConPty.Free;
  end;

  Assert.IsTrue(TFile.Exists(Probe), 'Child process did not execute the command');
  Assert.Contains(TFile.ReadAllText(Probe), 'TERMINAL4D_OK');
  TFile.Delete(Probe);
end;

procedure TTermConPtyTests.Start_ReaderReceivesPseudoConsoleInitialization;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  var Harness := TConPtyHarness.Create;
  var ConPty := TTermConPty.Create;
  try
    Harness.Attach(ConPty);
    ConPty.Start('cmd.exe', 120, 30);

    Assert.IsTrue(Harness.WaitForBytes(1, 5000), 'Reader thread received no data from the pseudo console');
  finally
    ConPty.Free;
    Harness.Free;
  end;
end;

procedure TTermConPtyTests.Stop_AfterStart_ClearsRunningState;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  var ConPty := TTermConPty.Create;
  try
    ConPty.Start('cmd.exe', 80, 25);
    Assert.IsTrue(ConPty.Running, 'Session should be running after Start');

    ConPty.Stop;
    Assert.IsFalse(ConPty.Running, 'Session should not be running after Stop');
  finally
    ConPty.Free;
  end;
end;

procedure TTermConPtyTests.Start_WithMissingExecutable_ReleasesHandlesOnFree;
begin
  var HandlesBefore: DWORD := 0;
  GetProcessHandleCount(GetCurrentProcess, HandlesBefore);

  var ConPty := TTermConPty.Create;
  try
    Assert.WillRaise(
      procedure
      begin
        ConPty.Start(MissingExecutable, 80, 25);
      end,
      ETermConPty);
  finally
    ConPty.Free;
  end;

  var HandlesAfter: DWORD := 0;
  GetProcessHandleCount(GetCurrentProcess, HandlesAfter);
  Assert.AreEqual(HandlesBefore, HandlesAfter);
end;

procedure TTermConPtyTests.Start_AfterFailedStart_ReleasesHandles;
begin
  var HandlesBefore: DWORD := 0;
  GetProcessHandleCount(GetCurrentProcess, HandlesBefore);

  const ConPty = TTermConPty.Create;
  try
    Assert.WillRaise(
      procedure
      begin
        ConPty.Start(MissingExecutable, 80, 25);
      end,
      ETermConPty);

    Assert.WillRaise(
      procedure
      begin
        ConPty.Start(MissingExecutable, 80, 25);
      end,
      ETermConPty);
  finally
    ConPty.Free;
  end;

  var HandlesAfter: DWORD := 0;
  GetProcessHandleCount(GetCurrentProcess, HandlesAfter);
  Assert.AreEqual(HandlesBefore, HandlesAfter);
end;

procedure TTermConPtyTests.Start_WithEnvironment_ChildSeesVariable;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  const ConPty = TTermConPty.Create;
  try
    ConPty.Environment.Values[ProbeVariable] := 'from-environment';

    const Output = RunAndCapture(ConPty, 'cmd.exe /c echo %%%s%%> "%s"');

    Assert.Contains(Output, 'from-environment');
  finally
    ConPty.Free;
  end;
end;

procedure TTermConPtyTests.Start_WithEmptyEnvironmentValue_ChildMissesInheritedVariable;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  SetEnvironmentVariable(ProbeVariable, 'inherited');
  const ConPty = TTermConPty.Create;
  try
    ConPty.Environment.Add(Format('%s=', [ProbeVariable]));

    const Output = RunAndCapture(ConPty, 'cmd.exe /c if defined %s (echo PRESENT) else (echo ABSENT)> "%s"');

    Assert.Contains(Output, 'ABSENT');
  finally
    ConPty.Free;
    SetEnvironmentVariable(ProbeVariable, nil);
  end;
end;

function TTermConPtyTests.RunAndCapture(const ConPty: TTermConPty; const CommandFormat: string): string;
begin
  const Probe = TPath.Combine(TPath.GetTempPath, 'terminal4d_env_probe.txt');
  if TFile.Exists(Probe) then
    TFile.Delete(Probe);

  ConPty.Start(Format(CommandFormat, [ProbeVariable, Probe]), 80, 25);
  Sleep(2000);
  ConPty.Stop;

  Assert.IsTrue(TFile.Exists(Probe), 'Child process did not execute the command');
  Result := TFile.ReadAllText(Probe);
  TFile.Delete(Probe);
end;

end.
