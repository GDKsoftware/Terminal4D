unit Terminal4D.Vcl.TerminalControl.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  [Category('Integration')]
  TTerminal4DControlTests = class
  public
    [Test]
    procedure OnTerminated_RestartWithOutputQueuedBehindExit_DropsOldOutput;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  Winapi.Windows,
  Terminal4D.Core.Emulator,
  Terminal4D.ConPty,
  Terminal4D.Vcl.TerminalControl;

type
  TTerminalHarness = class
  private const
    Command = 'cmd.exe /c ping -n 30 127.0.0.1 > nul';
    ControlWidth = 800;
    ControlHeight = 400;
    StartupDelayMs = 500;
    ThreadTimeoutMs = 5000;

  private
    FControl: TTerminal4DControl;
    FRestarted: Boolean;

    procedure RestartOnTerminated(Sender: TObject);
    function ConPty: TTermConPty;
    function Emulator: TTermEmulator;
    function PrivateField(const FieldName: string): TObject;

  public
    constructor Create;
    destructor Destroy; override;

    procedure Start;
    procedure QueueExitThenOutput(const Output: string);
    function ScreenContains(const Text: string): Boolean;

    property Restarted: Boolean read FRestarted;
  end;

constructor TTerminalHarness.Create;
begin
  inherited Create;
  FControl := TTerminal4DControl.CreateParented(HWND_MESSAGE);
  FControl.SetBounds(0, 0, ControlWidth, ControlHeight);
  FControl.OnTerminated := RestartOnTerminated;
end;

destructor TTerminalHarness.Destroy;
begin
  FControl.Free;
  inherited Destroy;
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

end.
