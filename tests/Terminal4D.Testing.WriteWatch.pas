unit Terminal4D.Testing.WriteWatch;

interface

type
  // Counts the memory pages that get written in the large blocks the process
  // asks for between Create and Destroy, so a test can state that an operation
  // leaves memory alone without timing it. It stands in for the memory manager
  // of the process and hands out the large blocks itself, so one watch exists
  // at a time, and every large block made while it exists must be released
  // before the watch is freed.
  TWriteWatch = class
  private const
    MaxBlocks = 64;
    MaxPagesPerBlock = 1024;

  private type
    TWatchedBlock = record
      Address: Pointer;
      Size: NativeInt;
    end;

  private class var
    FOriginalManager: TMemoryManagerEx;
    FBlocks: array[0..MaxBlocks - 1] of TWatchedBlock;
    FIsWatching: Boolean;

  private
    FOwnsTheWatch: Boolean;

    // The parameters are declared as TMemoryManagerEx declares them.
    class function WatchedGetMem(Size: NativeInt): Pointer; static;
    class function WatchedAllocMem(Size: NativeInt): Pointer; static;
    class function WatchedReallocMem(Block: Pointer; Size: NativeInt): Pointer; static;
    class function WatchedFreeMem(Block: Pointer): Integer; static;

    class function TryAllocateWatched(const Size: NativeInt; out Block: Pointer): Boolean; static;
    class function TryGetBlockIndex(const Block: Pointer; out Index: Integer): Boolean; static;

  public const
    SmallestWatchedSize = 16 * 1024;

  public
    constructor Create;
    destructor Destroy; override;

    // Forgets the writes so far.
    procedure Reset;
    function WrittenPages: Integer;
  end;

implementation

uses
  System.SysUtils,
  System.Math,
  Winapi.Windows;

const
  MEM_WRITE_WATCH = $00200000;

// Winapi.Windows does not declare these two.
function GetWriteWatch(Flags: DWORD; BaseAddress: Pointer; RegionSize: SIZE_T; Addresses: PPointer; var Count: ULONG_PTR; var Granularity: DWORD): UINT; stdcall;
  external kernel32 name 'GetWriteWatch';

function ResetWriteWatch(BaseAddress: Pointer; RegionSize: SIZE_T): UINT; stdcall;
  external kernel32 name 'ResetWriteWatch';

{ TWriteWatch }

class function TWriteWatch.WatchedReallocMem(Block: Pointer; Size: NativeInt): Pointer;
begin
  var Index: Integer;
  const IsWatchedBlock = TryGetBlockIndex(Block, Index);
  if not IsWatchedBlock then
  begin
    Result := FOriginalManager.ReallocMem(Block, Size);
    Exit;
  end;

  Result := WatchedGetMem(Size);
  const HasNewBlock = (Result <> nil);
  if not HasNewBlock then
    Exit;

  const BytesToKeep = Min(FBlocks[Index].Size, Size);
  Move(Block^, Result^, BytesToKeep);
  WatchedFreeMem(Block);
end;

class function TWriteWatch.WatchedGetMem(Size: NativeInt): Pointer;
begin
  const IsLargeBlock = (Size >= SmallestWatchedSize);
  if IsLargeBlock then
  begin
    const IsWatched = TryAllocateWatched(Size, Result);
    if IsWatched then
      Exit;
  end;

  Result := FOriginalManager.GetMem(Size);
end;

class function TWriteWatch.WatchedAllocMem(Size: NativeInt): Pointer;
begin
  const IsLargeBlock = (Size >= SmallestWatchedSize);
  if IsLargeBlock then
  begin
    // The pages of a new watched block are zero, as AllocMem promises.
    const IsWatched = TryAllocateWatched(Size, Result);
    if IsWatched then
      Exit;
  end;

  Result := FOriginalManager.AllocMem(Size);
end;

class function TWriteWatch.WatchedFreeMem(Block: Pointer): Integer;
begin
  var Index: Integer;
  const IsWatchedBlock = TryGetBlockIndex(Block, Index);
  if not IsWatchedBlock then
  begin
    Result := FOriginalManager.FreeMem(Block);
    Exit;
  end;

  FBlocks[Index].Address := nil;
  VirtualFree(Block, 0, MEM_RELEASE);
  Result := 0;
end;

// Takes a block from Windows with write tracking on, and a free slot to keep
// it in. Every thread of the process can get here at once, so a slot is
// claimed in one atomic step.
class function TWriteWatch.TryAllocateWatched(const Size: NativeInt; out Block: Pointer): Boolean;
begin
  Block := VirtualAlloc(nil, SIZE_T(Size), MEM_RESERVE or MEM_COMMIT or MEM_WRITE_WATCH, PAGE_READWRITE);
  const HasBlock = (Block <> nil);
  if not HasBlock then
    Exit(False);

  for var Index := 0 to MaxBlocks - 1 do
  begin
    const PreviousAddress = AtomicCmpExchange(FBlocks[Index].Address, Block, nil);
    const ClaimedTheSlot = (PreviousAddress = nil);
    if ClaimedTheSlot then
    begin
      FBlocks[Index].Size := Size;
      Exit(True);
    end;
  end;

  VirtualFree(Block, 0, MEM_RELEASE);
  Block := nil;
  Result := False;
end;

class function TWriteWatch.TryGetBlockIndex(const Block: Pointer; out Index: Integer): Boolean;
begin
  Index := 0;
  const CanBeWatched = (Block <> nil);
  if not CanBeWatched then
    Exit(False);

  for var Candidate := 0 to MaxBlocks - 1 do
  begin
    const IsThatBlock = (FBlocks[Candidate].Address = Block);
    if IsThatBlock then
    begin
      Index := Candidate;
      Exit(True);
    end;
  end;

  Result := False;
end;

constructor TWriteWatch.Create;
begin
  inherited Create;

  if FIsWatching then
    raise EInvalidOpException.Create('Another write watch is still watching');

  GetMemoryManager(FOriginalManager);
  FIsWatching := True;
  FOwnsTheWatch := True;

  var WatchingManager := FOriginalManager;
  WatchingManager.GetMem := WatchedGetMem;
  WatchingManager.AllocMem := WatchedAllocMem;
  WatchingManager.ReallocMem := WatchedReallocMem;
  WatchingManager.FreeMem := WatchedFreeMem;
  SetMemoryManager(WatchingManager);
end;

destructor TWriteWatch.Destroy;
begin
  if FOwnsTheWatch then
  begin
    SetMemoryManager(FOriginalManager);
    FIsWatching := False;
  end;

  inherited Destroy;
end;

procedure TWriteWatch.Reset;
begin
  for var Block in FBlocks do
  begin
    const IsInUse = (Block.Address <> nil);
    if IsInUse then
      ResetWriteWatch(Block.Address, SIZE_T(Block.Size));
  end;
end;

function TWriteWatch.WrittenPages: Integer;
begin
  Result := 0;
  var WrittenAddresses: array[0..MaxPagesPerBlock - 1] of Pointer;
  for var Block in FBlocks do
  begin
    const IsInUse = (Block.Address <> nil);
    if not IsInUse then
      Continue;

    var PageCount: ULONG_PTR := MaxPagesPerBlock;
    var PageSize: DWORD := 0;
    const ErrorCode = GetWriteWatch(0, Block.Address, SIZE_T(Block.Size), @WrittenAddresses[0], PageCount, PageSize);
    const ReadFailed = (ErrorCode <> 0);
    if ReadFailed then
      raise EInvalidOpException.Create('The written pages of a watched block cannot be read');

    Inc(Result, Integer(PageCount));
  end;
end;

end.
