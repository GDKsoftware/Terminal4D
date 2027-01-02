unit Terminal4D.Testing.WriteWatch.Tests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  // The block is a const parameter: passing it by value would count a
  // reference, which is a write to the first page of the block.
  TBlockWrite = reference to procedure(const Block: TBytes);

  [TestFixture]
  TWriteWatchTests = class
  private const
    PageSize = 4096;
    LargeBlockSize = 8 * PageSize;

  private
    function CountPagesWrittenIn(const BlockSize: Integer; const Write: TBlockWrite): Integer;

  public
    [Test]
    procedure WrittenPages_LargeBlockWrittenOnTwoPages_IsTwo;

    [Test]
    procedure WrittenPages_LargeBlockLeftAlone_IsZero;

    [Test]
    procedure WrittenPages_SmallBlockWritten_IsZero;
  end;

implementation

uses
  Terminal4D.Testing.WriteWatch;

{ TWriteWatchTests }

// The pages that Write touches in a block of BlockSize bytes. The block lives
// inside the watch, which has to see it being made and released.
function TWriteWatchTests.CountPagesWrittenIn(const BlockSize: Integer; const Write: TBlockWrite): Integer;
begin
  const Watch = TWriteWatch.Create;
  try
    var Block: TBytes;
    SetLength(Block, BlockSize);
    try
      Watch.Reset;

      Write(Block);

      Result := Watch.WrittenPages;
    finally
      Block := nil;
    end;
  finally
    Watch.Free;
  end;
end;

procedure TWriteWatchTests.WrittenPages_LargeBlockWrittenOnTwoPages_IsTwo;
begin
  const WrittenPages = CountPagesWrittenIn(LargeBlockSize,
    procedure(const Block: TBytes)
    begin
      Block[2 * PageSize] := 1;
      Block[5 * PageSize] := 1;
    end);

  Assert.AreEqual(2, WrittenPages);
end;

procedure TWriteWatchTests.WrittenPages_LargeBlockLeftAlone_IsZero;
begin
  const WrittenPages = CountPagesWrittenIn(LargeBlockSize,
    procedure(const Block: TBytes)
    begin
    end);

  Assert.AreEqual(0, WrittenPages);
end;

procedure TWriteWatchTests.WrittenPages_SmallBlockWritten_IsZero;
begin
  const SmallBlockSize = TWriteWatch.SmallestWatchedSize div 2;

  const WrittenPages = CountPagesWrittenIn(SmallBlockSize,
    procedure(const Block: TBytes)
    begin
      Block[0] := 1;
    end);

  Assert.AreEqual(0, WrittenPages);
end;

end.
