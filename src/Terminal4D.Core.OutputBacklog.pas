unit Terminal4D.Core.OutputBacklog;

interface

type
  // Counts the chunks of child output that wait for the main thread, so the
  // thread that reads the output cannot run ahead of it without limit.
  ITermOutputBacklog = interface
    ['{5B0C7E4F-2A61-4D0B-9C3E-7F1A6D84B2E9}']
    // For the reading thread. Waits while the backlog is full or paused, and
    // returns at once after Close.
    procedure Add;
    // For the main thread, once for every Add, after it processed the chunk.
    procedure Remove;
    // Keeps Add waiting until every counted chunk is removed and the pause time
    // has passed after that, so the main thread gets to its other messages.
    procedure Pause;
    procedure Close;
  end;

  TTermOutputBacklog = class(TInterfacedObject, ITermOutputBacklog)
  private
    FCapacity: Integer;
    FPauseMilliseconds: Cardinal;
    FCount: Integer;
    FPauseRequested: Boolean;
    FPausedUntil: UInt64;
    FClosed: Boolean;

    function IsBlocked: Boolean;
    function WaitTimeout: Cardinal;
    procedure StartPause;

  public
    constructor Create(const Capacity: Integer; const PauseMilliseconds: Cardinal);

    procedure Add;
    procedure Remove;
    procedure Pause;
    procedure Close;
  end;

implementation

uses
  System.Classes;

{ TTermOutputBacklog }

constructor TTermOutputBacklog.Create(const Capacity: Integer; const PauseMilliseconds: Cardinal);
begin
  inherited Create;
  FCapacity := Capacity;
  FPauseMilliseconds := PauseMilliseconds;
end;

procedure TTermOutputBacklog.Add;
begin
  TMonitor.Enter(Self);
  try
    while IsBlocked do
    begin
      TMonitor.Wait(Self, WaitTimeout);
    end;

    Inc(FCount);
  finally
    TMonitor.Exit(Self);
  end;
end;

function TTermOutputBacklog.IsBlocked: Boolean;
begin
  if FClosed then
    Exit(False);

  const IsFull = (FCount >= FCapacity);
  const IsPaused = (TThread.GetTickCount64 < FPausedUntil);
  Result := (IsFull or FPauseRequested or IsPaused);
end;

// A pause that runs ends by the clock; a full backlog and a requested pause
// end with a Remove, which wakes the waiting thread.
function TTermOutputBacklog.WaitTimeout: Cardinal;
begin
  const Tick = TThread.GetTickCount64;
  const WaitsForRemove = ((FCount >= FCapacity) or FPauseRequested);
  const PauseHasEnded = (Tick >= FPausedUntil);
  if WaitsForRemove or PauseHasEnded then
    Result := INFINITE
  else
    Result := Cardinal(FPausedUntil - Tick);
end;

procedure TTermOutputBacklog.Remove;
begin
  TMonitor.Enter(Self);
  try
    Dec(FCount);

    const IsDrained = (FCount <= 0);
    if FPauseRequested and IsDrained then
      StartPause;

    TMonitor.PulseAll(Self);
  finally
    TMonitor.Exit(Self);
  end;
end;

procedure TTermOutputBacklog.Pause;
begin
  TMonitor.Enter(Self);
  try
    const IsDrained = (FCount <= 0);
    if IsDrained then
      StartPause
    else
      FPauseRequested := True;
  finally
    TMonitor.Exit(Self);
  end;
end;

procedure TTermOutputBacklog.StartPause;
begin
  FPauseRequested := False;
  FPausedUntil := TThread.GetTickCount64 + FPauseMilliseconds;
end;

procedure TTermOutputBacklog.Close;
begin
  TMonitor.Enter(Self);
  try
    FClosed := True;
    TMonitor.PulseAll(Self);
  finally
    TMonitor.Exit(Self);
  end;
end;

end.
