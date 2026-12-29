unit Terminal4D.Core.ScreenBuffer.Tests;

{$SCOPEDENUMS ON}

interface

uses
  DUnitX.TestFramework,
  Terminal4D.Core.Defines,
  Terminal4D.Core.ScreenBuffer;

type
  [TestFixture]
  TTermScreenBufferTests = class
  private const
    DefaultRows = 5;
    DefaultCols = 10;

  private
    FBuffer: TTermScreenBuffer;

    function Style: TTermCellStyle;
    function CellText(const Row: Integer; const Col: Integer): string;
    procedure Put(const Text: string);
    function CreateBufferWithScrolledLines(const LineCount: Integer): TTermScreenBuffer;
    function ScrollbackLine(const Buffer: TTermScreenBuffer; const VirtualRow: Integer): string;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Create_WithValidSize_SetsSize;

    [Test]
    procedure Create_WithZeroRows_RaisesInvalidSize;

    [Test]
    procedure PutText_SingleChar_WritesCellAndAdvancesCursor;

    [Test]
    procedure PutText_UsesGivenStyle;

    [Test]
    procedure PutText_AtEndOfLine_DefersWrapUntilNextGlyph;

    [Test]
    procedure PutText_WideChar_OccupiesTwoColumns;

    [Test]
    procedure PutText_CombiningMark_AttachesToPreviousCell;

    [Test]
    procedure PutText_EndlessCombiningMarks_CapsCellText;

    [Test]
    procedure CarriageReturn_AfterText_MovesCursorToStartOfLine;

    [Test]
    procedure LineFeed_AtBottomRow_ScrollsContentUp;

    [Test]
    procedure ReverseLineFeed_AtTopRow_ScrollsContentDown;

    [Test]
    procedure MoveCursorTo_OutsideBuffer_RaisesInvalidPosition;

    [Test]
    procedure Clear_AfterText_FillsBufferWithEmptyCells;

    [Test]
    procedure ClearLine_MiddleRange_ClearsOnlyThatRange;

    [Test]
    procedure SetScrollRegion_LineFeedAtRegionBottom_ScrollsOnlyRegion;

    [Test]
    procedure InsertLines_ShiftsRowsDownWithinRegion;

    [Test]
    procedure DeleteLines_ShiftsRowsUpWithinRegion;

    [Test]
    procedure InsertChars_ShiftsCellsRight;

    [Test]
    procedure DeleteChars_ShiftsCellsLeft;

    [Test]
    procedure EraseChars_ClearsRangeWithoutShifting;

    [Test]
    procedure Resize_Smaller_PreservesTopLeftContent;

    [Test]
    procedure Resize_Smaller_ClampsCursor;

    [Test]
    procedure ScrollUp_AtFullScreen_PushesEvictedLineToHistory;

    [Test]
    procedure ScrollUp_WithinPartialRegion_DoesNotAddHistory;

    [Test]
    procedure ScrollUp_UpToHistoryCapacity_KeepsEveryLine;

    [Test]
    procedure ScrollUp_PastHistoryCapacity_KeepsTheNewestLines;

    [Test]
    procedure VirtualCell_RowBeforeHistory_ReturnsEmptyCell;

    [Test]
    [TestCase('StartOfRow', '0|', '|')]
    [TestCase('AfterText', '2|ab', '|')]
    [TestCase('PastWideCharacter', '5|ab'#$4E2D'c', '|')]
    [TestCase('PastEmptyCells', '7|ab'#$4E2D'c  ', '|')]
    procedure TextBeforeCursor_CursorOnRow_ReturnsTheTextLeftOfIt(const Col: Integer; const Expected: string);
  end;

implementation

uses
  System.SysUtils;

procedure TTermScreenBufferTests.Setup;
begin
  FBuffer := TTermScreenBuffer.Create(TTermSize.Create(DefaultRows, DefaultCols));
end;

procedure TTermScreenBufferTests.TearDown;
begin
  FBuffer.Free;
  FBuffer := nil;
end;

function TTermScreenBufferTests.Style: TTermCellStyle;
begin
  Result := TTermCellStyle.CreateDefault;
end;

function TTermScreenBufferTests.CellText(const Row: Integer; const Col: Integer): string;
begin
  Result := FBuffer.GetCell(TTermPosition.Create(Row, Col)).Text;
end;

procedure TTermScreenBufferTests.Put(const Text: string);
begin
  FBuffer.PutText(Text, Style);
end;

// Every line holds its own number and scrolls off a buffer of one row, so
// line N is the Nth line of the scrollback.
function TTermScreenBufferTests.CreateBufferWithScrolledLines(const LineCount: Integer): TTermScreenBuffer;
begin
  Result := TTermScreenBuffer.Create(TTermSize.Create(1, DefaultCols));
  for var Line := 0 to LineCount - 1 do
  begin
    Result.PutText(Line.ToString, Style);
    Result.CarriageReturn;
    Result.LineFeed;
  end;
end;

function TTermScreenBufferTests.ScrollbackLine(const Buffer: TTermScreenBuffer; const VirtualRow: Integer): string;
begin
  Result := '';
  for var Col := 0 to DefaultCols - 1 do
  begin
    const Cell = Buffer.VirtualCell(VirtualRow, Col);
    Result := Result + Cell.Text;
  end;
end;

procedure TTermScreenBufferTests.Create_WithValidSize_SetsSize;
begin
  Assert.AreEqual(DefaultRows, FBuffer.Size.Rows);
  Assert.AreEqual(DefaultCols, FBuffer.Size.Cols);
end;

procedure TTermScreenBufferTests.Create_WithZeroRows_RaisesInvalidSize;
begin
  Assert.WillRaise(
    procedure
    begin
      TTermScreenBuffer.Create(TTermSize.Create(0, DefaultCols)).Free;
    end,
    ETermInvalidSize);
end;

procedure TTermScreenBufferTests.PutText_SingleChar_WritesCellAndAdvancesCursor;
begin
  Put('A');

  Assert.AreEqual('A', CellText(0, 0));
  Assert.AreEqual(0, FBuffer.Cursor.Row);
  Assert.AreEqual(1, FBuffer.Cursor.Col);
end;

procedure TTermScreenBufferTests.PutText_UsesGivenStyle;
begin
  var UsedStyle := TTermCellStyle.CreateDefault;
  UsedStyle.Foreground := TTermColor.CreateIndexed(1);
  UsedStyle.Attributes := [TTermAttribute.Bold];

  FBuffer.PutText('A', UsedStyle);

  var Cell := FBuffer.GetCell(TTermPosition.Create(0, 0));
  Assert.IsTrue(Cell.Style.Foreground = TTermColor.CreateIndexed(1));
  Assert.IsTrue(TTermAttribute.Bold in Cell.Style.Attributes);
end;

procedure TTermScreenBufferTests.PutText_AtEndOfLine_DefersWrapUntilNextGlyph;
begin
  Put(StringOfChar('X', DefaultCols));

  Assert.IsTrue(FBuffer.PendingWrap, 'Cursor should hold at last column with pending wrap');
  Assert.AreEqual(DefaultCols - 1, FBuffer.Cursor.Col);

  Put('Y');

  Assert.AreEqual('Y', CellText(1, 0));
  Assert.AreEqual(1, FBuffer.Cursor.Row);
end;

procedure TTermScreenBufferTests.PutText_WideChar_OccupiesTwoColumns;
begin
  const Han = #$4E16;
  Put(Han);

  var Lead := FBuffer.GetCell(TTermPosition.Create(0, 0));
  var Spacer := FBuffer.GetCell(TTermPosition.Create(0, 1));
  Assert.AreEqual(Han, Lead.Text);
  Assert.AreEqual<Byte>(2, Lead.Width);
  Assert.IsTrue(Spacer.IsSpacer);
  Assert.AreEqual(2, FBuffer.Cursor.Col);
end;

procedure TTermScreenBufferTests.PutText_CombiningMark_AttachesToPreviousCell;
begin
  Put('e'#$0301);

  var Cell := FBuffer.GetCell(TTermPosition.Create(0, 0));
  Assert.AreEqual('e'#$0301, Cell.Text);
  Assert.AreEqual(1, FBuffer.Cursor.Col);
end;

procedure TTermScreenBufferTests.PutText_EndlessCombiningMarks_CapsCellText;
begin
  const CombiningMarks = StringOfChar(#$0301, 10000);
  const Text = Format('e%s', [CombiningMarks]);

  Put(Text);

  const Cell = FBuffer.GetCell(TTermPosition.Create(0, 0));
  const FitsInCell = (Cell.Text.Length <= TTermScreenBuffer.MaxCellTextLength);
  Assert.IsTrue(FitsInCell);
  Assert.AreEqual(1, FBuffer.Cursor.Col);
end;

procedure TTermScreenBufferTests.CarriageReturn_AfterText_MovesCursorToStartOfLine;
begin
  Put('ABC');

  FBuffer.CarriageReturn;

  Assert.AreEqual(0, FBuffer.Cursor.Col);
  Assert.AreEqual(0, FBuffer.Cursor.Row);
end;

procedure TTermScreenBufferTests.LineFeed_AtBottomRow_ScrollsContentUp;
begin
  Put('TOP');
  FBuffer.MoveCursorTo(TTermPosition.Create(DefaultRows - 1, 0));

  FBuffer.LineFeed;

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual(DefaultRows - 1, FBuffer.Cursor.Row);
end;

procedure TTermScreenBufferTests.ReverseLineFeed_AtTopRow_ScrollsContentDown;
begin
  Put('TOP');
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));

  FBuffer.ReverseLineFeed;

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('T', CellText(1, 0));
end;

procedure TTermScreenBufferTests.MoveCursorTo_OutsideBuffer_RaisesInvalidPosition;
begin
  Assert.WillRaise(
    procedure
    begin
      FBuffer.MoveCursorTo(TTermPosition.Create(DefaultRows, 0));
    end,
    ETermInvalidPosition);
end;

procedure TTermScreenBufferTests.Clear_AfterText_FillsBufferWithEmptyCells;
begin
  Put('ABC');

  FBuffer.Clear(Style);

  Assert.IsTrue(FBuffer.GetCell(TTermPosition.Create(0, 0)).IsEmpty);
end;

procedure TTermScreenBufferTests.ClearLine_MiddleRange_ClearsOnlyThatRange;
begin
  Put('ABCDE');

  FBuffer.ClearLine(0, 1, 3, Style);

  Assert.AreEqual('A', CellText(0, 0));
  Assert.AreEqual('', CellText(0, 2));
  Assert.AreEqual('E', CellText(0, 4));
end;

procedure TTermScreenBufferTests.SetScrollRegion_LineFeedAtRegionBottom_ScrollsOnlyRegion;
begin
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));
  Put('R0');
  FBuffer.MoveCursorTo(TTermPosition.Create(1, 0));
  Put('R1');
  FBuffer.MoveCursorTo(TTermPosition.Create(2, 0));
  Put('R2');

  FBuffer.SetScrollRegion(1, 2);
  FBuffer.MoveCursorTo(TTermPosition.Create(2, 0));
  FBuffer.LineFeed;

  Assert.AreEqual('R', CellText(0, 0), 'Row above region stays put');
  Assert.AreEqual('R', CellText(1, 0), 'Region scrolled up');
  Assert.AreEqual('2', CellText(1, 1));
end;

procedure TTermScreenBufferTests.InsertLines_ShiftsRowsDownWithinRegion;
begin
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));
  Put('AA');
  FBuffer.MoveCursorTo(TTermPosition.Create(1, 0));
  Put('BB');

  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));
  FBuffer.InsertLines(1);

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('A', CellText(1, 0));
  Assert.AreEqual('B', CellText(2, 0));
end;

procedure TTermScreenBufferTests.DeleteLines_ShiftsRowsUpWithinRegion;
begin
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));
  Put('AA');
  FBuffer.MoveCursorTo(TTermPosition.Create(1, 0));
  Put('BB');

  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));
  FBuffer.DeleteLines(1);

  Assert.AreEqual('B', CellText(0, 0));
end;

procedure TTermScreenBufferTests.InsertChars_ShiftsCellsRight;
begin
  Put('ABC');
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));

  FBuffer.InsertChars(2, Style);

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('', CellText(0, 1));
  Assert.AreEqual('A', CellText(0, 2));
  Assert.AreEqual('B', CellText(0, 3));
end;

procedure TTermScreenBufferTests.DeleteChars_ShiftsCellsLeft;
begin
  Put('ABC');
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 0));

  FBuffer.DeleteChars(1, Style);

  Assert.AreEqual('B', CellText(0, 0));
  Assert.AreEqual('C', CellText(0, 1));
end;

procedure TTermScreenBufferTests.EraseChars_ClearsRangeWithoutShifting;
begin
  Put('ABCDE');
  FBuffer.MoveCursorTo(TTermPosition.Create(0, 1));

  FBuffer.EraseChars(2, Style);

  Assert.AreEqual('A', CellText(0, 0));
  Assert.AreEqual('', CellText(0, 1));
  Assert.AreEqual('', CellText(0, 2));
  Assert.AreEqual('D', CellText(0, 3));
end;

procedure TTermScreenBufferTests.Resize_Smaller_PreservesTopLeftContent;
begin
  Put('AB');

  FBuffer.Resize(TTermSize.Create(2, 3));

  Assert.AreEqual('A', CellText(0, 0));
  Assert.AreEqual(2, FBuffer.Size.Rows);
  Assert.AreEqual(3, FBuffer.Size.Cols);
end;

procedure TTermScreenBufferTests.Resize_Smaller_ClampsCursor;
begin
  FBuffer.MoveCursorTo(TTermPosition.Create(DefaultRows - 1, DefaultCols - 1));

  FBuffer.Resize(TTermSize.Create(2, 3));

  Assert.AreEqual(1, FBuffer.Cursor.Row);
  Assert.AreEqual(2, FBuffer.Cursor.Col);
end;

procedure TTermScreenBufferTests.ScrollUp_AtFullScreen_PushesEvictedLineToHistory;
begin
  Put('R0');
  FBuffer.MoveCursorTo(TTermPosition.Create(DefaultRows - 1, 0));

  FBuffer.LineFeed;

  Assert.AreEqual(1, FBuffer.ScrollbackCount);
  Assert.AreEqual('R', FBuffer.VirtualCell(0, 0).Text);
  Assert.AreEqual('0', FBuffer.VirtualCell(0, 1).Text);
end;

procedure TTermScreenBufferTests.ScrollUp_WithinPartialRegion_DoesNotAddHistory;
begin
  FBuffer.SetScrollRegion(1, 3);
  FBuffer.MoveCursorTo(TTermPosition.Create(3, 0));

  FBuffer.LineFeed;

  Assert.AreEqual(0, FBuffer.ScrollbackCount);
end;

procedure TTermScreenBufferTests.ScrollUp_UpToHistoryCapacity_KeepsEveryLine;
begin
  const Buffer = CreateBufferWithScrolledLines(TTermScreenBuffer.MaxHistory);
  try
    Assert.AreEqual(TTermScreenBuffer.MaxHistory, Buffer.ScrollbackCount);
    Assert.AreEqual('0', ScrollbackLine(Buffer, 0));
    Assert.AreEqual('4999', ScrollbackLine(Buffer, TTermScreenBuffer.MaxHistory - 1));
  finally
    Buffer.Free;
  end;
end;

procedure TTermScreenBufferTests.ScrollUp_PastHistoryCapacity_KeepsTheNewestLines;
begin
  const Buffer = CreateBufferWithScrolledLines(TTermScreenBuffer.MaxHistory + 3);
  try
    Assert.AreEqual(TTermScreenBuffer.MaxHistory, Buffer.ScrollbackCount);
    Assert.AreEqual('3', ScrollbackLine(Buffer, 0));
    Assert.AreEqual('4', ScrollbackLine(Buffer, 1));
    Assert.AreEqual('5002', ScrollbackLine(Buffer, TTermScreenBuffer.MaxHistory - 1));
  finally
    Buffer.Free;
  end;
end;

procedure TTermScreenBufferTests.VirtualCell_RowBeforeHistory_ReturnsEmptyCell;
begin
  const Buffer = CreateBufferWithScrolledLines(TTermScreenBuffer.MaxHistory + 3);
  try
    const Cell = Buffer.VirtualCell(-1, 0);

    Assert.IsTrue(Cell.IsEmpty);
  finally
    Buffer.Free;
  end;
end;

procedure TTermScreenBufferTests.TextBeforeCursor_CursorOnRow_ReturnsTheTextLeftOfIt(const Col: Integer; const Expected: string);
begin
  Put('ab'#$4E2D'c');
  FBuffer.MoveCursorTo(TTermPosition.Create(0, Col));

  const Actual = FBuffer.TextBeforeCursor;

  Assert.AreEqual(Expected, Actual);
end;

end.
