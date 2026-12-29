unit Terminal4D.ConPty.Tests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  Terminal4D.ConPty;

type
  // These tests validate the ConPTY plumbing (process spawn, command line,
  // pipe, reader thread, lifecycle and cleanup) from a console-hosted test
  // runner. Rendering of a child's output in the control is exercised by the
  // demo application.
  [TestFixture]
  [Category('Integration')]
  TTermConPtyTests = class
  private const
    MissingExecutable = 'terminal4d-missing-executable.exe';
    ProbeVariable     = 'TERMINAL4D_ENV_PROBE';
    ChildGreeting     = 'TERMINAL4D_CHILD_GREETING';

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

    [Test]
    procedure Start_HostOutputRedirected_ChildWritesToPseudoConsole;
  end;

  // The writer gets the write end of a pipe that the test reads, or leaves
  // unread, in place of a child process.
  [TestFixture]
  TTermWriterThreadTests = class
  private const
    BlockSize = 1024 * 1024;
    QuietMs = 500;
    PollMs = 20;
    PipeReadFailed = 'Could not read the pipe';

  private
    FReadEnd: THandle;
    FWriteEnd: THandle;
    FWriter: TTermWriterThread;

    function Block(const Fill: Byte): TBytes;
    function ReadBlock: TBytes;
    function ReadUntilQuiet: Int64;
    function BytesInPipe: Cardinal;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Write_NobodyReadsThePipe_ReturnsAtOnce;

    [Test]
    procedure Write_BelowMaxPendingBytes_DeliversEveryBlockInOrder;

    [Test]
    procedure Write_AboveMaxPendingBytes_DropsTheRest;
  end;

implementation

uses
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
    function WaitForText(const Text: string; const TimeoutMs: Integer): Boolean;
  end;

  // Points the standard output and standard error of this process at a pipe
  // for as long as the object lives, the way a host started with redirected
  // output has them.
  TStandardOutputRedirection = class
  private
    FReadEnd: THandle;
    FWriteEnd: THandle;
    FOriginalOutput: THandle;
    FOriginalError: THandle;

  public
    constructor Create;
    destructor Destroy; override;

    function BytesReceived: Cardinal;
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

function TConPtyHarness.WaitForText(const Text: string; const TimeoutMs: Integer): Boolean;
begin
  const Elapsed = TStopwatch.StartNew;
  while Elapsed.ElapsedMilliseconds < TimeoutMs do
  begin
    FLock.Enter;
    try
      const Received = TEncoding.ANSI.GetString(FOutput);
      if Received.Contains(Text) then
        Exit(True);
    finally
      FLock.Leave;
    end;
    Sleep(50);
  end;
  Result := False;
end;

{ TStandardOutputRedirection }

constructor TStandardOutputRedirection.Create;
begin
  inherited Create;

  var Inheritable := Default(TSecurityAttributes);
  Inheritable.nLength        := SizeOf(Inheritable);
  Inheritable.bInheritHandle := True;
  const Created = CreatePipe(FReadEnd, FWriteEnd, @Inheritable, 0);
  Assert.IsTrue(Created, 'Could not create the pipe that receives the redirected output');

  FOriginalOutput := GetStdHandle(STD_OUTPUT_HANDLE);
  FOriginalError  := GetStdHandle(STD_ERROR_HANDLE);
  SetStdHandle(STD_OUTPUT_HANDLE, FWriteEnd);
  SetStdHandle(STD_ERROR_HANDLE, FWriteEnd);
end;

destructor TStandardOutputRedirection.Destroy;
begin
  SetStdHandle(STD_OUTPUT_HANDLE, FOriginalOutput);
  SetStdHandle(STD_ERROR_HANDLE, FOriginalError);
  CloseHandle(FWriteEnd);
  CloseHandle(FReadEnd);

  inherited Destroy;
end;

function TStandardOutputRedirection.BytesReceived: Cardinal;
begin
  Result := 0;
  const Counted = PeekNamedPipe(FReadEnd, nil, 0, nil, @Result, nil);
  Assert.IsTrue(Counted, 'Could not count the redirected output');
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

procedure TTermConPtyTests.Start_HostOutputRedirected_ChildWritesToPseudoConsole;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  const ReadTimeoutMs = 10000;
  const Redirection = TStandardOutputRedirection.Create;
  const Harness = TConPtyHarness.Create;
  const ConPty = TTermConPty.Create;
  try
    Harness.Attach(ConPty);
    const Command = Format('cmd.exe /c echo %0:s& echo %0:s 1>&2', [ChildGreeting]);
    ConPty.Start(Command, 80, 25);

    const ReachedPseudoConsole = Harness.WaitForText(ChildGreeting, ReadTimeoutMs);
    ConPty.Stop;
    const BytesRedirected = Redirection.BytesReceived;

    Assert.IsTrue(ReachedPseudoConsole, 'The output of the child did not arrive through the pseudo console');
    Assert.AreEqual<Cardinal>(0, BytesRedirected, 'The child wrote to the standard output or error of the host');
  finally
    ConPty.Free;
    Harness.Free;
    Redirection.Free;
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

{ TTermWriterThreadTests }

procedure TTermWriterThreadTests.Setup;
begin
  Assert.IsTrue(CreatePipe(FReadEnd, FWriteEnd, nil, 0), 'Could not create the pipe');
  FWriter := TTermWriterThread.Create(FWriteEnd);
end;

procedure TTermWriterThreadTests.TearDown;
begin
  // Breaks the pipe, which ends a write that still waits for a reader.
  CloseHandle(FReadEnd);
  FWriter.Free;
  CloseHandle(FWriteEnd);
end;

function TTermWriterThreadTests.Block(const Fill: Byte): TBytes;
begin
  SetLength(Result, BlockSize);
  FillChar(Result[0], BlockSize, Fill);
end;

function TTermWriterThreadTests.ReadBlock: TBytes;
begin
  SetLength(Result, BlockSize);
  var Offset := 0;
  while Offset < BlockSize do
  begin
    var BytesRead: DWORD := 0;
    Assert.IsTrue(ReadFile(FReadEnd, Result[Offset], DWORD(BlockSize - Offset), BytesRead, nil), PipeReadFailed);
    Inc(Offset, BytesRead);
  end;
end;

function TTermWriterThreadTests.ReadUntilQuiet: Int64;
begin
  Result := 0;
  var Buffer: TBytes;
  SetLength(Buffer, BlockSize);
  const Quiet = TStopwatch.StartNew;
  while Quiet.ElapsedMilliseconds < QuietMs do
  begin
    const HasData = (BytesInPipe > 0);
    if not HasData then
    begin
      Sleep(PollMs);
      Continue;
    end;

    var BytesRead: DWORD := 0;
    Assert.IsTrue(ReadFile(FReadEnd, Buffer[0], BlockSize, BytesRead, nil), PipeReadFailed);
    Inc(Result, BytesRead);
    Quiet.Reset;
    Quiet.Start;
  end;
end;

function TTermWriterThreadTests.BytesInPipe: Cardinal;
begin
  Result := 0;
  Assert.IsTrue(PeekNamedPipe(FReadEnd, nil, 0, nil, @Result, nil), PipeReadFailed);
end;

procedure TTermWriterThreadTests.Write_NobodyReadsThePipe_ReturnsAtOnce;
begin
  const MaxWriteMs = 1000;
  const Input = Block(1);
  const Elapsed = TStopwatch.StartNew;

  FWriter.Write(Input);

  Assert.IsTrue(Elapsed.ElapsedMilliseconds < MaxWriteMs, 'Write waited for a reader');
end;

procedure TTermWriterThreadTests.Write_BelowMaxPendingBytes_DeliversEveryBlockInOrder;
begin
  const BlockCount = TTermWriterThread.MaxPendingBytes div BlockSize;
  for var Fill := 1 to BlockCount do
  begin
    const Input = Block(Byte(Fill));
    FWriter.Write(Input);
  end;

  for var Fill := 1 to BlockCount do
  begin
    const Received = ReadBlock;
    Assert.AreEqual<Byte>(Byte(Fill), Received[0]);
    Assert.AreEqual<Byte>(Byte(Fill), Received[BlockSize - 1]);
  end;
end;

procedure TTermWriterThreadTests.Write_AboveMaxPendingBytes_DropsTheRest;
begin
  const BlockCount = 4 * (TTermWriterThread.MaxPendingBytes div BlockSize);
  const BytesWritten = Int64(BlockCount) * BlockSize;
  for var Fill := 1 to BlockCount do
  begin
    const Input = Block(Byte(Fill));
    FWriter.Write(Input);
  end;

  const BytesDelivered = ReadUntilQuiet;

  // One block is on its way to the pipe and one more is accepted at the limit.
  const MaxDelivered = TTermWriterThread.MaxPendingBytes + 2 * BlockSize;
  Assert.IsTrue(BytesDelivered >= TTermWriterThread.MaxPendingBytes, 'Blocks below the limit were dropped');
  Assert.IsTrue(BytesDelivered <= MaxDelivered, 'Blocks above the limit were kept');
  Assert.IsTrue(BytesDelivered < BytesWritten);
end;

end.
