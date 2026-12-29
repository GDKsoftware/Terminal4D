unit Terminal4D.ConPty;

{$SCOPEDENUMS ON}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Terminal4D.Core.Defines,
  Terminal4D.Core.Environment;

type
  ETermConPty = class(ETerminal4D);
  ETermConPtyUnavailable = class(ETermConPty);

  TTermDataEvent = reference to procedure(const Data: TBytes);
  TTermExitEvent = reference to procedure(const ExitCode: Cardinal);

  TTermReaderThread = class(TThread)
  private
    FSource: THandle;
    FOnData: TTermDataEvent;
  protected
    procedure Execute; override;
  public
    constructor Create(const Source: THandle; const OnData: TTermDataEvent);
  end;

  // Writes input to the child on its own thread, so a child that reads slowly
  // or not at all never makes the caller of Write wait.
  TTermWriterThread = class(TThread)
  private
    FTarget: THandle;
    FPending: TQueue<TBytes>;
    FPendingBytes: Int64;

    function TryTakeNext(out Input: TBytes): Boolean;
    function WriteToTarget(const Input: TBytes): Boolean;

  protected
    procedure Execute; override;
    procedure TerminatedSet; override;

  public const
    MaxPendingBytes = 4 * 1024 * 1024;

  public
    constructor Create(const Target: THandle);
    destructor Destroy; override;

    // Returns at once. Input is dropped while more than MaxPendingBytes wait
    // for the child to read them.
    procedure Write(const Input: TBytes);
  end;

  TTermExitThread = class(TThread)
  private
    FProcess: THandle;
    FOnExit: TProc;
  protected
    procedure Execute; override;
  public
    constructor Create(const Process: THandle; const OnExit: TProc);
  end;

  TTermConPty = class
  private
    FConsole: THandle;
    FInputWrite: THandle;
    FOutputRead: THandle;
    FChildInputRead: THandle;
    FChildOutputWrite: THandle;
    FProcess: TProcessInformation;
    FAttributeList: PProcThreadAttributeList;
    FReader: TTermReaderThread;
    FWriter: TTermWriterThread;
    FExitMonitor: TTermExitThread;
    FRunning: Boolean;
    FExitNotified: Boolean;
    FOnData: TTermDataEvent;
    FOnExit: TTermExitEvent;
    FEnvironment: TStrings;

    procedure CreatePipesAndConsole(const Cols: Integer; const Rows: Integer);
    procedure SpawnProcess(const Command: string; const WorkingDir: string);
    function BuildEnvironmentBlock: string;
    function CurrentEnvironment: TArray<string>;
    procedure StartReader;
    procedure StartExitMonitor;
    procedure ClosePseudoConsoleSideHandles;
    procedure HandleReaderData(const Data: TBytes);
    procedure NotifyExit;
    procedure EnsureProcessTerminated;
    procedure GuardAvailable;

  public
    constructor Create;
    destructor Destroy; override;

    class function IsAvailable: Boolean; static;

    procedure Start(const Command: string; const Cols: Integer; const Rows: Integer; const WorkingDir: string = '');
    // Queues a copy of Data for the child and returns at once; see TTermWriterThread.Write.
    procedure Write(const Data: TBytes);
    procedure WriteText(const Text: string);
    procedure Resize(const Cols: Integer; const Rows: Integer);
    procedure Stop;

    property Running: Boolean read FRunning;
    // NAME=VALUE pairs applied on top of the environment of this process when
    // the child starts. An empty value removes the variable for the child.
    property Environment: TStrings read FEnvironment;
    property OnData: TTermDataEvent read FOnData write FOnData;
    property OnExit: TTermExitEvent read FOnExit write FOnExit;
  end;

implementation

const
  ProcThreadAttributePseudoConsole = $00020016;

function UpdateProcThreadAttributeRaw(lpAttributeList: PProcThreadAttributeList; dwFlags: DWORD;
  Attribute: NativeUInt; lpValue: Pointer; cbSize: NativeUInt; lpPreviousValue: Pointer;
  lpReturnSize: Pointer): BOOL; stdcall; external kernel32 name 'UpdateProcThreadAttribute';

type
  TStartupInfoExW = record
    StartupInfo: TStartupInfo;
    lpAttributeList: PProcThreadAttributeList;
  end;

  TCreatePseudoConsole = function(Size: DWORD; hInput: THandle; hOutput: THandle;
    dwFlags: DWORD; out phPC: THandle): HRESULT; stdcall;
  TResizePseudoConsole = function(hPC: THandle; Size: DWORD): HRESULT; stdcall;
  TClosePseudoConsole = procedure(hPC: THandle); stdcall;

var
  GCreatePseudoConsole: TCreatePseudoConsole = nil;
  GResizePseudoConsole: TResizePseudoConsole = nil;
  GClosePseudoConsole: TClosePseudoConsole = nil;
  GApiLoaded: Boolean = False;
  GApiAvailable: Boolean = False;

function LoadConPtyApi: Boolean;
begin
  if GApiLoaded then
    Exit(GApiAvailable);

  GApiLoaded := True;
  const Module = GetModuleHandle(kernel32);
  GCreatePseudoConsole := GetProcAddress(Module, 'CreatePseudoConsole');
  GResizePseudoConsole := GetProcAddress(Module, 'ResizePseudoConsole');
  GClosePseudoConsole := GetProcAddress(Module, 'ClosePseudoConsole');
  GApiAvailable := (Assigned(GCreatePseudoConsole) and Assigned(GResizePseudoConsole) and Assigned(GClosePseudoConsole));
  Result := GApiAvailable;
end;

function PackCoord(const Cols: Integer; const Rows: Integer): DWORD;
begin
  Result := (DWORD(Cols) and $FFFF) or (DWORD(Rows) shl 16);
end;

{ TTermReaderThread }

constructor TTermReaderThread.Create(const Source: THandle; const OnData: TTermDataEvent);
begin
  inherited Create(False);
  FSource := Source;
  FOnData := OnData;
end;

procedure TTermReaderThread.Execute;
begin
  const BufferSize: DWORD = 4096;
  var Buffer: TBytes;
  SetLength(Buffer, BufferSize);
  while not Terminated do
  begin
    var BytesRead: DWORD := 0;
    var Ok := ReadFile(FSource, Buffer[0], BufferSize, BytesRead, nil);
    var HasData := (Ok and (BytesRead > 0));
    if not HasData then
      Break;

    const ChunkSize = Integer(BytesRead);
    var Chunk: TBytes;
    SetLength(Chunk, ChunkSize);
    Move(Buffer[0], Chunk[0], ChunkSize);
    if Assigned(FOnData) then
      FOnData(Chunk);
  end;
end;

{ TTermWriterThread }

constructor TTermWriterThread.Create(const Target: THandle);
begin
  FTarget := Target;
  FPending := TQueue<TBytes>.Create;
  inherited Create(False);
end;

destructor TTermWriterThread.Destroy;
begin
  inherited Destroy;
  FPending.Free;
end;

procedure TTermWriterThread.Write(const Input: TBytes);
begin
  TMonitor.Enter(FPending);
  try
    const HasRoom = (FPendingBytes <= MaxPendingBytes);
    if not HasRoom then
      Exit;

    FPending.Enqueue(Input);
    Inc(FPendingBytes, Length(Input));
    TMonitor.Pulse(FPending);
  finally
    TMonitor.Exit(FPending);
  end;
end;

procedure TTermWriterThread.Execute;
begin
  var Input: TBytes;
  while TryTakeNext(Input) do
  begin
    const Written = WriteToTarget(Input);
    if not Written then
      Break;
  end;
end;

function TTermWriterThread.TryTakeNext(out Input: TBytes): Boolean;
begin
  TMonitor.Enter(FPending);
  try
    while (FPending.Count = 0) and (not Terminated) do
    begin
      TMonitor.Wait(FPending, INFINITE);
    end;

    if Terminated then
      Exit(False);

    Input := FPending.Dequeue;
    Dec(FPendingBytes, Length(Input));
    Result := True;
  finally
    TMonitor.Exit(FPending);
  end;
end;

function TTermWriterThread.WriteToTarget(const Input: TBytes): Boolean;
begin
  // A single WriteFile may write only part of the buffer once the pipe
  // buffer fills up (large pastes); keep writing until everything is out.
  var Offset := 0;
  while Offset < Length(Input) do
  begin
    var BytesWritten: DWORD := 0;
    const BytesToWrite = DWORD(Length(Input) - Offset);
    const Written = WriteFile(FTarget, Input[Offset], BytesToWrite, BytesWritten, nil);
    if (not Written) or (BytesWritten = 0) then
      Exit(False);

    Inc(Offset, BytesWritten);
  end;
  Result := True;
end;

// Runs on the thread that calls Terminate: wakes a writer that waits for data
// and ends a write that waits for the child.
procedure TTermWriterThread.TerminatedSet;
begin
  inherited TerminatedSet;

  TMonitor.Enter(FPending);
  try
    TMonitor.PulseAll(FPending);
  finally
    TMonitor.Exit(FPending);
  end;
  CancelIoEx(FTarget, nil);
end;

{ TTermExitThread }

constructor TTermExitThread.Create(const Process: THandle; const OnExit: TProc);
begin
  inherited Create(False);
  FProcess := Process;
  FOnExit := OnExit;
end;

procedure TTermExitThread.Execute;
begin
  WaitForSingleObject(FProcess, INFINITE);
  if Assigned(FOnExit) then
    FOnExit();
end;

{ TTermConPty }

constructor TTermConPty.Create;
begin
  inherited Create;
  FConsole := 0;
  FInputWrite := INVALID_HANDLE_VALUE;
  FOutputRead := INVALID_HANDLE_VALUE;
  FRunning := False;
  FEnvironment := TStringList.Create;
end;

destructor TTermConPty.Destroy;
begin
  Stop;
  FEnvironment.Free;
  inherited Destroy;
end;

class function TTermConPty.IsAvailable: Boolean;
begin
  Result := LoadConPtyApi;
end;

procedure TTermConPty.GuardAvailable;
begin
  if not LoadConPtyApi then
    raise ETermConPtyUnavailable.Create('The Windows Pseudo Console (ConPTY) API is not available on this system');
end;

procedure TTermConPty.Start(const Command: string; const Cols: Integer; const Rows: Integer; const WorkingDir: string);
begin
  GuardAvailable;
  if FRunning then
    raise ETermConPty.Create('ConPTY session is already running');

  try
    CreatePipesAndConsole(Cols, Rows);
    SpawnProcess(Command, WorkingDir);
  except
    Stop;
    raise;
  end;

  ClosePseudoConsoleSideHandles;
  FWriter := TTermWriterThread.Create(FInputWrite);
  FRunning := True;
  FExitNotified := False;
  StartReader;
  StartExitMonitor;
end;

procedure TTermConPty.CreatePipesAndConsole(const Cols: Integer; const Rows: Integer);
begin
  var InputCreated := CreatePipe(FChildInputRead, FInputWrite, nil, 0);
  var OutputCreated := CreatePipe(FOutputRead, FChildOutputWrite, nil, 0);
  var PipesCreated := (InputCreated and OutputCreated);
  if not PipesCreated then
    raise ETermConPty.Create('Failed to create ConPTY communication pipes');

  var Created := GCreatePseudoConsole(PackCoord(Cols, Rows), FChildInputRead, FChildOutputWrite, 0, FConsole);
  var Succeeded := (Created = S_OK);
  if not Succeeded then
  begin
    FConsole := 0;
    raise ETermConPty.CreateFmt('CreatePseudoConsole failed with HRESULT 0x%.8x', [Created]);
  end;
end;

procedure TTermConPty.SpawnProcess(const Command: string; const WorkingDir: string);
begin
  var AttributeSize: NativeUInt := 0;
  InitializeProcThreadAttributeList(nil, 1, 0, AttributeSize);
  FAttributeList := AllocMem(NativeInt(AttributeSize));

  var ListReady := InitializeProcThreadAttributeList(FAttributeList, 1, 0, AttributeSize);
  if not ListReady then
  begin
    FreeMem(FAttributeList);
    FAttributeList := nil;
    raise ETermConPty.Create('Failed to initialize process attribute list');
  end;

  var Updated := UpdateProcThreadAttributeRaw(FAttributeList, 0, ProcThreadAttributePseudoConsole,
    Pointer(FConsole), SizeOf(FConsole), nil, nil);
  if not Updated then
    raise ETermConPty.CreateFmt('Failed to attach pseudo console to process attributes (error %d)', [GetLastError]);

  var StartupInfo := System.Default(TStartupInfoExW);
  StartupInfo.StartupInfo.cb := SizeOf(TStartupInfoExW);
  // With this flag and the three standard handles left at zero, the child opens
  // its standard handles on the pseudo console. Without the flag it gets the
  // standard handles of this process, which point elsewhere when they are redirected.
  StartupInfo.StartupInfo.dwFlags := STARTF_USESTDHANDLES;
  StartupInfo.lpAttributeList := FAttributeList;

  var CommandLine := Command;
  UniqueString(CommandLine);

  var WorkingDirPtr: PChar := nil;
  var HasWorkingDir := (not WorkingDir.IsEmpty);
  if HasWorkingDir then
    WorkingDirPtr := PChar(WorkingDir);

  const EnvironmentBlock = BuildEnvironmentBlock;
  const CreationFlags = EXTENDED_STARTUPINFO_PRESENT or CREATE_UNICODE_ENVIRONMENT;

  var Spawned := CreateProcess(nil, PChar(CommandLine), nil, nil, False,
    CreationFlags, PChar(EnvironmentBlock), WorkingDirPtr,
    StartupInfo.StartupInfo, FProcess);
  if not Spawned then
    raise ETermConPty.CreateFmt('CreateProcess failed for "%s" (error %d)', [Command, GetLastError]);
end;

function TTermConPty.BuildEnvironmentBlock: string;
begin
  const Current = CurrentEnvironment;
  const Variables = TTermEnvironment.Merge(Current, FEnvironment);
  Result := TTermEnvironment.ToBlock(Variables);
end;

function TTermConPty.CurrentEnvironment: TArray<string>;
begin
  Result := [];
  const Block = GetEnvironmentStrings;
  try
    var Entry := Block;
    while Entry^ <> #0 do
    begin
      Result := Result + [string(Entry)];
      Inc(Entry, StrLen(Entry) + 1);
    end;
  finally
    FreeEnvironmentStrings(Block);
  end;
end;

procedure TTermConPty.ClosePseudoConsoleSideHandles;
begin
  if FChildInputRead <> 0 then
  begin
    CloseHandle(FChildInputRead);
    FChildInputRead := 0;
  end;

  if FChildOutputWrite <> 0 then
  begin
    CloseHandle(FChildOutputWrite);
    FChildOutputWrite := 0;
  end;

  if FProcess.hThread <> 0 then
  begin
    CloseHandle(FProcess.hThread);
    FProcess.hThread := 0;
  end;
end;

procedure TTermConPty.StartReader;
begin
  FReader := TTermReaderThread.Create(FOutputRead,
    procedure(const Data: TBytes)
    begin
      HandleReaderData(Data);
    end);
end;

procedure TTermConPty.StartExitMonitor;
begin
  FExitMonitor := TTermExitThread.Create(FProcess.hProcess,
    procedure
    begin
      NotifyExit;
    end);
end;

procedure TTermConPty.HandleReaderData(const Data: TBytes);
begin
  if Assigned(FOnData) then
    FOnData(Data);
end;

procedure TTermConPty.NotifyExit;
begin
  if FExitNotified then
    Exit;
  FExitNotified := True;
  FRunning := False;

  var ExitCode: DWORD := 0;
  GetExitCodeProcess(FProcess.hProcess, ExitCode);
  if Assigned(FOnExit) then
    FOnExit(ExitCode);
end;

procedure TTermConPty.EnsureProcessTerminated;
begin
  var HasProcess := (FProcess.hProcess <> 0);
  if not HasProcess then
    Exit;

  var StillRunning := (WaitForSingleObject(FProcess.hProcess, 2000) <> WAIT_OBJECT_0);
  if StillRunning then
    TerminateProcess(FProcess.hProcess, 0);
end;

procedure TTermConPty.Write(const Data: TBytes);
begin
  var HasData := (Length(Data) > 0);
  if (not FRunning) or (not HasData) then
    Exit;

  const Input = Copy(Data);
  FWriter.Write(Input);
end;

procedure TTermConPty.WriteText(const Text: string);
begin
  Write(TEncoding.UTF8.GetBytes(Text));
end;

procedure TTermConPty.Resize(const Cols: Integer; const Rows: Integer);
begin
  var HasConsole := (FConsole <> 0);
  if HasConsole then
    GResizePseudoConsole(FConsole, PackCoord(Cols, Rows));
end;

procedure TTermConPty.Stop;
begin
  if FConsole <> 0 then
  begin
    GClosePseudoConsole(FConsole);
    FConsole := 0;
  end;

  ClosePseudoConsoleSideHandles;
  EnsureProcessTerminated;

  if Assigned(FReader) then
  begin
    FReader.WaitFor;
    FReader.Free;
    FReader := nil;
  end;

  if Assigned(FWriter) then
  begin
    FWriter.Free;
    FWriter := nil;
  end;

  if Assigned(FExitMonitor) then
  begin
    FExitMonitor.WaitFor;
    FExitMonitor.Free;
    FExitMonitor := nil;
  end;

  if FProcess.hProcess <> 0 then
  begin
    CloseHandle(FProcess.hProcess);
    FProcess.hProcess := 0;
  end;

  if Assigned(FAttributeList) then
  begin
    DeleteProcThreadAttributeList(FAttributeList);
    FreeMem(FAttributeList);
    FAttributeList := nil;
  end;

  if FInputWrite <> INVALID_HANDLE_VALUE then
  begin
    CloseHandle(FInputWrite);
    FInputWrite := INVALID_HANDLE_VALUE;
  end;

  if FOutputRead <> INVALID_HANDLE_VALUE then
  begin
    CloseHandle(FOutputRead);
    FOutputRead := INVALID_HANDLE_VALUE;
  end;

  FRunning := False;
end;

end.
