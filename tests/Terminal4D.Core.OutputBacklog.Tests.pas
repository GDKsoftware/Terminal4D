unit Terminal4D.Core.OutputBacklog.Tests;

interface

uses
  System.Classes,
  System.SyncObjs,
  DUnitX.TestFramework,
  Terminal4D.Core.OutputBacklog;

type
  [TestFixture]
  TTermOutputBacklogTests = class
  private const
    Capacity = 2;
    PauseMs = 50;
    LongPauseMs = 60000;
    StillWaitingMs = 150;
    ReleaseTimeoutMs = 5000;
    ReturnedWhileFull = 'Add returned while the backlog was full';

  private
    FBacklog: ITermOutputBacklog;
    FAdded: TEvent;
    FAddingThread: TThread;

    procedure FillToCapacity;
    procedure AddOnOtherThread;
    function AddIsWaiting: Boolean;
    function AddReturned: Boolean;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Add_BelowCapacity_ReturnsWithoutWaiting;

    [Test]
    procedure Add_AtCapacity_WaitsUntilAChunkIsRemoved;

    [Test]
    procedure Close_WithWaitingAdd_LetsItReturn;

    [Test]
    procedure Add_AfterClose_ReturnsAtCapacity;

    [Test]
    procedure Pause_WithCountedChunks_KeepsAddWaitingUntilAllAreRemoved;

    [Test]
    procedure Pause_OnEmptyBacklog_KeepsAddWaitingForThePauseTime;

    [Test]
    procedure Pause_AfterThePauseTime_LetsAddReturn;
  end;

implementation

{ TTermOutputBacklogTests }

procedure TTermOutputBacklogTests.Setup;
begin
  FBacklog := TTermOutputBacklog.Create(Capacity, PauseMs);
  FAdded := TEvent.Create(nil, True, False, '');
end;

procedure TTermOutputBacklogTests.TearDown;
begin
  FBacklog.Close;
  if Assigned(FAddingThread) then
  begin
    FAddingThread.WaitFor;
    FAddingThread.Free;
    FAddingThread := nil;
  end;

  FAdded.Free;
  FBacklog := nil;
end;

procedure TTermOutputBacklogTests.FillToCapacity;
begin
  for var Chunk := 1 to Capacity do
  begin
    FBacklog.Add;
  end;
end;

procedure TTermOutputBacklogTests.AddOnOtherThread;
begin
  const Backlog = FBacklog;
  const Added = FAdded;
  FAddingThread := TThread.CreateAnonymousThread(
    procedure
    begin
      Backlog.Add;
      Added.SetEvent;
    end);
  FAddingThread.FreeOnTerminate := False;
  FAddingThread.Start;
end;

function TTermOutputBacklogTests.AddIsWaiting: Boolean;
begin
  Result := (FAdded.WaitFor(StillWaitingMs) = TWaitResult.wrTimeout);
end;

function TTermOutputBacklogTests.AddReturned: Boolean;
begin
  Result := (FAdded.WaitFor(ReleaseTimeoutMs) = TWaitResult.wrSignaled);
end;

procedure TTermOutputBacklogTests.Add_BelowCapacity_ReturnsWithoutWaiting;
begin
  FBacklog.Add;

  AddOnOtherThread;

  Assert.IsTrue(AddReturned);
end;

procedure TTermOutputBacklogTests.Add_AtCapacity_WaitsUntilAChunkIsRemoved;
begin
  FillToCapacity;

  AddOnOtherThread;
  const WaitedWhileFull = AddIsWaiting;
  FBacklog.Remove;

  Assert.IsTrue(WaitedWhileFull, ReturnedWhileFull);
  Assert.IsTrue(AddReturned, 'Add kept waiting after a chunk was removed');
end;

procedure TTermOutputBacklogTests.Close_WithWaitingAdd_LetsItReturn;
begin
  FillToCapacity;
  AddOnOtherThread;
  const WaitedWhileFull = AddIsWaiting;

  FBacklog.Close;

  Assert.IsTrue(WaitedWhileFull, ReturnedWhileFull);
  Assert.IsTrue(AddReturned, 'Add kept waiting after Close');
end;

procedure TTermOutputBacklogTests.Add_AfterClose_ReturnsAtCapacity;
begin
  FillToCapacity;
  FBacklog.Close;

  AddOnOtherThread;

  Assert.IsTrue(AddReturned);
end;

procedure TTermOutputBacklogTests.Pause_WithCountedChunks_KeepsAddWaitingUntilAllAreRemoved;
begin
  FBacklog.Add;
  FBacklog.Pause;

  AddOnOtherThread;
  const WaitedWhileCounted = AddIsWaiting;
  FBacklog.Remove;

  Assert.IsTrue(WaitedWhileCounted, 'Add returned while a chunk was still counted');
  Assert.IsTrue(AddReturned, 'Add kept waiting after the pause');
end;

procedure TTermOutputBacklogTests.Pause_OnEmptyBacklog_KeepsAddWaitingForThePauseTime;
begin
  FBacklog := TTermOutputBacklog.Create(Capacity, LongPauseMs);
  FBacklog.Pause;

  AddOnOtherThread;

  Assert.IsTrue(AddIsWaiting);
end;

procedure TTermOutputBacklogTests.Pause_AfterThePauseTime_LetsAddReturn;
begin
  FBacklog.Pause;

  AddOnOtherThread;

  Assert.IsTrue(AddReturned);
end;

end.
