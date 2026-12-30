unit Terminal4D.Testing.AllocationCounter;

interface

type
  // Counts the memory blocks the process asks for between Create and Destroy,
  // so a test can state what an operation costs without timing it. It stands
  // in for the memory manager of the process, so one counter exists at a time.
  TAllocationCounter = class
  private class var
    FOriginalManager: TMemoryManagerEx;
    FAllocations: Integer;
    FIsCounting: Boolean;

  private
    FOwnsTheCount: Boolean;

    // The parameters are declared as TMemoryManagerEx declares them.
    class function CountGetMem(Size: NativeInt): Pointer; static;
    class function CountAllocMem(Size: NativeInt): Pointer; static;
    class function CountReallocMem(Block: Pointer; Size: NativeInt): Pointer; static;

  public
    constructor Create;
    destructor Destroy; override;

    function Allocations: Integer;
  end;

implementation

uses
  System.SysUtils;

{ TAllocationCounter }

class function TAllocationCounter.CountGetMem(Size: NativeInt): Pointer;
begin
  AtomicIncrement(FAllocations);
  Result := FOriginalManager.GetMem(Size);
end;

class function TAllocationCounter.CountAllocMem(Size: NativeInt): Pointer;
begin
  AtomicIncrement(FAllocations);
  Result := FOriginalManager.AllocMem(Size);
end;

class function TAllocationCounter.CountReallocMem(Block: Pointer; Size: NativeInt): Pointer;
begin
  AtomicIncrement(FAllocations);
  Result := FOriginalManager.ReallocMem(Block, Size);
end;

constructor TAllocationCounter.Create;
begin
  inherited Create;

  if FIsCounting then
    raise EInvalidOpException.Create('Another allocation counter is still counting');

  GetMemoryManager(FOriginalManager);
  FAllocations := 0;
  FIsCounting := True;
  FOwnsTheCount := True;

  var CountingManager := FOriginalManager;
  CountingManager.GetMem := CountGetMem;
  CountingManager.AllocMem := CountAllocMem;
  CountingManager.ReallocMem := CountReallocMem;
  SetMemoryManager(CountingManager);
end;

destructor TAllocationCounter.Destroy;
begin
  if FOwnsTheCount then
  begin
    SetMemoryManager(FOriginalManager);
    FIsCounting := False;
  end;

  inherited Destroy;
end;

function TAllocationCounter.Allocations: Integer;
begin
  Result := FAllocations;
end;

end.
