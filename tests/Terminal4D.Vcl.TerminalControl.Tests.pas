unit Terminal4D.Vcl.TerminalControl.Tests;

interface

uses
  DUnitX.TestFramework,
  Terminal4D.Core.Emulator,
  Terminal4D.Vcl.TerminalControl;

type
  [TestFixture]
  TTerminal4DScrollbackTests = class
  private
    FControl: TTerminal4DControl;
    FScrollbackChangeCount: Integer;
    FScrollbackPositionChangeCount: Integer;

    procedure ScrollbackChanged(Sender: TObject);
    procedure ScrollbackPositionChanged(Sender: TObject);
    function Emulator: TTermEmulator;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure ScrollbackCount_ReflectsHistory;

    [Test]
    procedure VisibleRowCount_MatchesEmulatorRows;

    [Test]
    procedure ScrollOffset_WithinHistory_UpdatesAndRaisesPositionChange;

    [Test]
    procedure ScrollOffset_BelowZero_ClampsToZero;

    [Test]
    procedure ScrollOffset_AboveHistory_ClampsToHistoryCount;

    [Test]
    procedure ScrollOffset_UnchangedValue_DoesNotRaisePositionChange;
  end;

  [TestFixture]
  [Category('Integration')]
  TTerminal4DControlTests = class
  public
    [Test]
    procedure OnTerminated_RestartWithOutputQueuedBehindExit_DropsOldOutput;

    [Test]
    procedure OnData_MainThreadDoesNotProcess_ReaderWaitsWithTheRestOfTheOutput;

    [Test]
    procedure OnData_MainThreadProcesses_ShowsAllOutput;

    [Test]
    procedure OnData_NewScrollbackLine_RaisesScrollbackChange;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.SyncObjs,
  System.Diagnostics,
  Winapi.Windows,
  Terminal4D.ConPty;

type
  TTerminalHarness = class
  private const
    Command = 'cmd.exe /c ping -n 30 127.0.0.1 > nul';
    ControlWidth = 800;
    ControlHeight = 400;
    StartupDelayMs = 500;
    ThreadTimeoutMs = 5000;
    ProcessingPollMs = 10;
    LineFormat = #13#10'T4DLINE%d.';

  private
    FControl: TTerminal4DControl;
    FRestarted: Boolean;
    FWriter: TThread;
    FLinesWritten: Integer;
    FScrollbackChangeCount: Integer;

    procedure RestartOnTerminated(Sender: TObject);
    procedure ScrollbackChanged(Sender: TObject);
    function ConPty: TTermConPty;
    function Emulator: TTermEmulator;
    function PrivateField(const FieldName: string): TObject;

  public
    constructor Create;
    destructor Destroy; override;

    procedure Start;
    procedure QueueExitThenOutput(const Output: string);
    procedure WriteLinesFromOtherThread(const Count: Integer);
    procedure ProcessUntilAllLinesAreWritten;
    procedure ResetScrollbackChangeCount;
    function ScreenContains(const Text: string): Boolean;

    property Restarted: Boolean read FRestarted;
    property LinesWritten: Integer read FLinesWritten;
  end;

procedure TTerminal4DScrollbackTests.Setup;
begin
  FControl := TTerminal4DControl.CreateParented(HWND_MESSAGE);
  FControl.SetBounds(0, 0, 800, 400);
  FScrollbackChangeCount := 0;
  FScrollbackPositionChangeCount := 0;
  FControl.OnScrollbackChange := ScrollbackChanged;
  FControl.OnScrollbackPositionChange := ScrollbackPositionChanged;
end;

procedure TTerminal4DScrollbackTests.TearDown;
begin
  FControl.Free;
end;

procedure TTerminal4DScrollbackTests.ScrollbackChanged(Sender: TObject);
begin
  Inc(FScrollbackChangeCount);
end;

procedure TTerminal4DScrollbackTests.ScrollbackPositionChanged(Sender: TObject);
begin
  Inc(FScrollbackPositionChangeCount);
end;

function TTerminal4DScrollbackTests.Emulator: TTermEmulator;
begin
  const Context = TRttiContext.Create;
  const ControlType = Context.GetType(TTerminal4DControl);
  const Field = ControlType.GetField('FEmulator');
  Result := Field.GetValue(FControl).AsObject as TTermEmulator;
end;

procedure TTerminal4DScrollbackTests.ScrollbackCount_ReflectsHistory;
begin
  Emulator.ActiveBuffer.ScrollUp(2);

  Assert.AreEqual(2, FControl.ScrollbackCount);
end;

procedure TTerminal4DScrollbackTests.VisibleRowCount_MatchesEmulatorRows;
begin
  Assert.AreEqual(Emulator.ActiveBuffer.Size.Rows, FControl.VisibleRowCount);
end;

procedure TTerminal4DScrollbackTests.ScrollOffset_WithinHistory_UpdatesAndRaisesPositionChange;
begin
  Emulator.ActiveBuffer.ScrollUp(2);
  FControl.ScrollOffset := 1;

  Assert.AreEqual(1, FControl.ScrollOffset);
  Assert.AreEqual(1, FScrollbackPositionChangeCount);
end;

procedure TTerminal4DScrollbackTests.ScrollOffset_BelowZero_ClampsToZero;
begin
  Emulator.ActiveBuffer.ScrollUp(2);
  FControl.ScrollOffset := -1;

  Assert.AreEqual(0, FControl.ScrollOffset);
  Assert.AreEqual(0, FScrollbackPositionChangeCount);
end;

procedure TTerminal4DScrollbackTests.ScrollOffset_AboveHistory_ClampsToHistoryCount;
begin
  Emulator.ActiveBuffer.ScrollUp(2);
  FControl.ScrollOffset := 3;

  Assert.AreEqual(2, FControl.ScrollOffset);
  Assert.AreEqual(1, FScrollbackPositionChangeCount);
end;

procedure TTerminal4DScrollbackTests.ScrollOffset_UnchangedValue_DoesNotRaisePositionChange;
begin
  Emulator.ActiveBuffer.ScrollUp(2);
  FControl.ScrollOffset := 1;
  FControl.ScrollOffset := 1;

  Assert.AreEqual(1, FControl.ScrollOffset);
  Assert.AreEqual(1, FScrollbackPositionChangeCount);
end;

constructor TTerminalHarness.Create;
begin
  inherited Create;
  FControl := TTerminal4DControl.CreateParented(HWND_MESSAGE);
  FControl.SetBounds(0, 0, ControlWidth, ControlHeight);
  FControl.OnTerminated := RestartOnTerminated;
  FControl.OnScrollbackChange := ScrollbackChanged;
end;

destructor TTerminalHarness.Destroy;
begin
  // Stops the session first, which lets a writer that waits for the main thread go on.
  FControl.Free;
  if Assigned(FWriter) then
  begin
    FWriter.WaitFor;
    FWriter.Free;
  end;
  inherited Destroy;
end;

procedure TTerminalHarness.ScrollbackChanged(Sender: TObject);
begin
  Inc(FScrollbackChangeCount);
end;

procedure TTerminalHarness.ResetScrollbackChangeCount;
begin
  FScrollbackChangeCount := 0;
end;

procedure TTerminalHarness.Start;
begin
  FControl.Start(Command);
  Sleep(StartupDelayMs);
  CheckSynchronize;
end;

procedure TTerminalHarness.RestartOnTerminated(Sender: TObject);
begin
  if FRestarted then
    Exit;

  FRestarted := True;
  FControl.Start(Command);
end;

procedure TTerminalHarness.QueueExitThenOutput(const Output: string);
begin
  const CurrentConPty = ConPty;
  const OnExit = CurrentConPty.OnExit;
  const OnData = CurrentConPty.OnData;
  const OutputBytes = TEncoding.UTF8.GetBytes(Output);

  const Worker = TThread.CreateAnonymousThread(
    procedure
    begin
      OnExit(0);
      OnData(OutputBytes);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    WaitForSingleObject(Worker.Handle, ThreadTimeoutMs);

    CheckSynchronize;
  finally
    Worker.Free;
  end;
end;

procedure TTerminalHarness.WriteLinesFromOtherThread(const Count: Integer);
begin
  const OnData = ConPty.OnData;

  FWriter := TThread.CreateAnonymousThread(
    procedure
    begin
      for var Line := 1 to Count do
      begin
        const Text = Format(LineFormat, [Line]);
        const Output = TEncoding.UTF8.GetBytes(Text);
        OnData(Output);
        TInterlocked.Increment(FLinesWritten);
      end;
    end);
  FWriter.FreeOnTerminate := False;
  FWriter.Start;
end;

procedure TTerminalHarness.ProcessUntilAllLinesAreWritten;
begin
  const Elapsed = TStopwatch.StartNew;
  while (not FWriter.Finished) and (Elapsed.ElapsedMilliseconds < ThreadTimeoutMs) do
  begin
    CheckSynchronize(ProcessingPollMs);
  end;
  CheckSynchronize;
end;

function TTerminalHarness.ConPty: TTermConPty;
begin
  Result := PrivateField('FConPty') as TTermConPty;
end;

function TTerminalHarness.ScreenContains(const Text: string): Boolean;
begin
  const Buffer = Emulator.ActiveBuffer;
  const VirtualRows = Buffer.ScrollbackCount + Buffer.Size.Rows;
  for var VirtualRow := 0 to VirtualRows - 1 do
  begin
    var Line := '';
    for var Col := 0 to Buffer.Size.Cols - 1 do
    begin
      const Cell = Buffer.VirtualCell(VirtualRow, Col);
      Line := Line + Cell.Text;
    end;

    const Found = (Line.Contains(Text));
    if Found then
      Exit(True);
  end;
  Result := False;
end;

function TTerminalHarness.Emulator: TTermEmulator;
begin
  Result := PrivateField('FEmulator') as TTermEmulator;
end;

function TTerminalHarness.PrivateField(const FieldName: string): TObject;
begin
  const Context = TRttiContext.Create;
  const ControlType = Context.GetType(TTerminal4DControl);
  const Field = ControlType.GetField(FieldName);
  const FieldValue = Field.GetValue(FControl);
  Result := FieldValue.AsObject;
end;

procedure TTerminal4DControlTests.OnTerminated_RestartWithOutputQueuedBehindExit_DropsOldOutput;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  const StaleOutput = 'T4DSTALEOUTPUT';
  const Harness = TTerminalHarness.Create;
  try
    Harness.Start;

    Harness.QueueExitThenOutput(StaleOutput);

    const HasStaleOutput = Harness.ScreenContains(StaleOutput);
    Assert.IsTrue(Harness.Restarted, 'OnTerminated did not run');
    Assert.IsFalse(HasStaleOutput, 'Output of the old session reached the restarted session');
  finally
    Harness.Free;
  end;
end;

procedure TTerminal4DControlTests.OnData_MainThreadDoesNotProcess_ReaderWaitsWithTheRestOfTheOutput;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  const LineCount = 500;
  const UnprocessedMs = 500;
  const Harness = TTerminalHarness.Create;
  try
    Harness.Start;

    Harness.WriteLinesFromOtherThread(LineCount);
    Sleep(UnprocessedMs);
    const WrittenWithoutProcessing = Harness.LinesWritten;
    Harness.ProcessUntilAllLinesAreWritten;

    Assert.IsTrue(WrittenWithoutProcessing < LineCount, 'The reader handed over all output while the main thread processed none');
    Assert.AreEqual(LineCount, Harness.LinesWritten);
  finally
    Harness.Free;
  end;
end;

procedure TTerminal4DControlTests.OnData_MainThreadProcesses_ShowsAllOutput;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  const LineCount = 500;
  const Harness = TTerminalHarness.Create;
  try
    Harness.Start;

    Harness.WriteLinesFromOtherThread(LineCount);
    Harness.ProcessUntilAllLinesAreWritten;

    Assert.IsTrue(Harness.ScreenContains('T4DLINE1.'), 'The first line did not reach the screen');
    Assert.IsTrue(Harness.ScreenContains('T4DLINE500.'), 'The last line did not reach the screen');
  finally
    Harness.Free;
  end;
end;

procedure TTerminal4DControlTests.OnData_NewScrollbackLine_RaisesScrollbackChange;
begin
  if not TTermConPty.IsAvailable then
    Exit;

  const Harness = TTerminalHarness.Create;
  try
    Harness.Start;
    Harness.WriteLinesFromOtherThread(40);
    Harness.ProcessUntilAllLinesAreWritten;
    Harness.ResetScrollbackChangeCount;

    Harness.WriteLinesFromOtherThread(1);
    Harness.ProcessUntilAllLinesAreWritten;

    Assert.IsTrue(Harness.FScrollbackChangeCount > 0,
      'New lines in the history did not raise OnScrollbackChange');
  finally
    Harness.Free;
  end;
end;

end.
