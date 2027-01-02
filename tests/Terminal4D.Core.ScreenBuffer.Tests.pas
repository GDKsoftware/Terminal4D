unit Terminal4D.Core.ScreenBuffer.Tests;

{$SCOPEDENUMS ON}

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  Terminal4D.Core.Defines,
  Terminal4D.Core.ScreenBuffer;

type
  TLineMove = (ScrollUp, ScrollDown, InsertLines, DeleteLines);
  TCellWrite = (PutText, CombiningMark, InsertChars, DeleteChars, EraseChars, Clear, ClearLine, PutTextThenResize);
  TErase = (Clear, ClearLine, EraseChars);
  TRowErase = (AtOnce, InTwoParts);

  [TestFixture]
  TTermScreenBufferTests = class
  private const
    DefaultRows = 5;
    DefaultCols = 10;
    CountAboveScreenHeight = 999;
    Repeats = 100;
    // Wide enough for the cells of one row to span several memory pages.
    ColsOfWatchedRows = 2000;
    RowText = 'text';

  private
    FBuffer: TTermScreenBuffer;

    function Style: TTermCellStyle;
    function CellText(const Row: Integer; const Col: Integer): string;
    procedure Put(const Text: string);
    function CreateBufferWithScrolledLines(const LineCount: Integer): TTermScreenBuffer;
    function ScrollbackLine(const Buffer: TTermScreenBuffer; const VirtualRow: Integer): string;
    procedure LabelRows;
    procedure MoveCursor(const Row: Integer; const Col: Integer);
    procedure PutOnEveryRow(const Text: string; const TextStyle: TTermCellStyle);
    function FirstColumn: string;
    function ScrollbackFirstColumn: string;
    procedure MoveLines(const Move: TLineMove; const Count: Integer);
    function VisibleStyle: TTermCellStyle;
    procedure WriteOnEveryRow(const Write: TCellWrite);
    procedure FillScrollbackToCapacity;
    function CountAllocations(const Action: TProc): Integer;
    function IsUnusedCell(const Cell: TTermCell): Boolean;
    function HasOnlyUnusedCells: Boolean;
    procedure EraseEveryRow(const Erase: TErase; const EraseStyle: TTermCellStyle);
    function HasOnlyBlankCells(const BlankStyle: TTermCellStyle): Boolean;
    function IsBlankCell(const Cell: TTermCell; const BlankStyle: TTermCellStyle): Boolean;
    function ScreenCell(const Row: Integer; const Col: Integer): TTermCell;
    function OtherVisibleStyle: TTermCellStyle;
    procedure EraseRows(const RowErase: TRowErase; const EraseStyle: TTermCellStyle);
    function CellsAfterErasing(const RowErase: TRowErase; const Action: TProc): string;
    function DescribeCells: string;
    function DescribeCell(const Cell: TTermCell): string;
    function DescribeColor(const Color: TTermColor): string;
    function CountWrittenPages(const Prepare: TProc; const Action: TProc): Integer;
    procedure AssertAtMostOnePagePerRow(const WrittenPages: Integer);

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
    [TestCase('WholeScreenTwoLines', '0,4,2,CDE..,AB')]
    [TestCase('WholeScreenEveryLine', '0,4,5,.....,ABCDE')]
    [TestCase('WholeScreenCountAboveHeight', '0,4,999,.....,ABCDE')]
    [TestCase('WholeScreenNoLines', '0,4,0,ABCDE,-')]
    [TestCase('RegionOneLine', '1,3,1,ACD.E,-')]
    [TestCase('RegionCountAboveHeight', '1,3,999,A...E,-')]
    [TestCase('RegionAtTopOneLine', '0,2,1,BC.DE,A')]
    [TestCase('RegionAtTopCountAboveHeight', '0,2,999,...DE,ABC')]
    procedure ScrollUp_LabelledRows_MovesTheRegionUp(const Top: Integer; const Bottom: Integer; const Count: Integer; const ExpectedScreen: string; const ExpectedScrollback: string);

    [Test]
    [TestCase('WholeScreenTwoLines', '0,4,2,..ABC')]
    [TestCase('WholeScreenCountAboveHeight', '0,4,999,.....')]
    [TestCase('WholeScreenNoLines', '0,4,0,ABCDE')]
    [TestCase('RegionOneLine', '1,3,1,A.BCE')]
    [TestCase('RegionCountAboveHeight', '1,3,999,A...E')]
    procedure ScrollDown_LabelledRows_MovesTheRegionDown(const Top: Integer; const Bottom: Integer; const Count: Integer; const ExpectedScreen: string);

    [Test]
    [TestCase('WholeScreenTwoLines', '0,4,1,2,A..BC')]
    [TestCase('WholeScreenCountAboveHeight', '0,4,1,999,A....')]
    [TestCase('WholeScreenNoLines', '0,4,1,0,ABCDE')]
    [TestCase('BottomRow', '0,4,4,1,ABCD.')]
    [TestCase('RegionOneLine', '1,3,2,1,AB.CE')]
    [TestCase('RegionCountAboveHeight', '1,3,1,999,A...E')]
    [TestCase('CursorAboveRegion', '1,3,0,1,ABCDE')]
    [TestCase('CursorBelowRegion', '1,3,4,1,ABCDE')]
    procedure InsertLines_LabelledRows_MovesTheRowsFromTheCursorDown(const Top: Integer; const Bottom: Integer; const CursorRow: Integer; const Count: Integer; const ExpectedScreen: string);

    [Test]
    [TestCase('WholeScreenTwoLines', '0,4,1,2,ADE..')]
    [TestCase('WholeScreenCountAboveHeight', '0,4,1,999,A....')]
    [TestCase('WholeScreenNoLines', '0,4,1,0,ABCDE')]
    [TestCase('BottomRow', '0,4,4,1,ABCD.')]
    [TestCase('RegionOneLine', '1,3,2,1,ABD.E')]
    [TestCase('RegionCountAboveHeight', '1,3,1,999,A...E')]
    [TestCase('CursorAboveRegion', '1,3,0,1,ABCDE')]
    [TestCase('CursorBelowRegion', '1,3,4,1,ABCDE')]
    procedure DeleteLines_LabelledRows_MovesTheRowsBelowTheCursorUp(const Top: Integer; const Bottom: Integer; const CursorRow: Integer; const Count: Integer; const ExpectedScreen: string);

    [Test]
    [TestCase('ScrollUp', 'ScrollUp')]
    [TestCase('ScrollDown', 'ScrollDown')]
    [TestCase('InsertLines', 'InsertLines')]
    [TestCase('DeleteLines', 'DeleteLines')]
    procedure MoveLines_StyledWideText_LeavesUnusedCells(const Move: TLineMove);

    [Test]
    [TestCase('ScrollUp', 'ScrollUp')]
    [TestCase('ScrollDown', 'ScrollDown')]
    [TestCase('InsertLines', 'InsertLines')]
    [TestCase('DeleteLines', 'DeleteLines')]
    procedure MoveLines_CursorInTheMiddle_KeepsTheCursor(const Move: TLineMove);

    [Test]
    [TestCase('PutText', 'PutText')]
    [TestCase('CombiningMark', 'CombiningMark')]
    [TestCase('InsertChars', 'InsertChars')]
    [TestCase('DeleteChars', 'DeleteChars')]
    [TestCase('EraseChars', 'EraseChars')]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('PutTextThenResize', 'PutTextThenResize')]
    procedure ScrollUp_CellsWrittenOnEmptyRows_LeavesUnusedCells(const Write: TCellWrite);

    [Test]
    procedure ScrollUp_WrittenRowsReturnFromFullScrollback_LeavesUnusedCells;

    [Test]
    procedure ScrollUp_HistoryDisabled_AddsNoScrollback;

    [Test]
    procedure ScrollUp_ScreenChangesAfterwards_KeepsTheScrolledLines;

    [Test]
    procedure ScrollUp_SeveralLinesPastHistoryCapacity_KeepsTheNewestLines;

    [Test]
    procedure ScrollUp_WiderAfterFullScrollback_GivesRowsOfTheNewWidth;

    [Test]
    [TestCase('ScrollUpInRegion', 'ScrollUp,1')]
    [TestCase('ScrollDown', 'ScrollDown,0')]
    [TestCase('InsertLines', 'InsertLines,0')]
    [TestCase('DeleteLines', 'DeleteLines,0')]
    procedure MoveLines_Repeated_AllocatesNoMemory(const Move: TLineMove; const RegionTop: Integer);

    [Test]
    procedure ScrollUp_ScrollbackAtCapacity_AllocatesNoMemory;

    [Test]
    procedure LineFeed_ScrollbackAtCapacity_AllocatesNoMemory;

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_StyledWideTextWithVisibleStyle_GivesEveryCellThatStyle(const Erase: TErase);

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_StyledWideTextWithDefaultStyle_LeavesUnusedCells(const Erase: TErase);

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_PartOfErasedRowsHasVisibleStyle_LeavesUnusedCells(const Erase: TErase);

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_VisibleStyleOnErasedRows_GivesEveryCellThatStyle(const Erase: TErase);

    [Test]
    [TestCase('PutText', 'PutText')]
    [TestCase('CombiningMark', 'CombiningMark')]
    [TestCase('InsertChars', 'InsertChars')]
    [TestCase('DeleteChars', 'DeleteChars')]
    [TestCase('EraseChars', 'EraseChars')]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('PutTextThenResize', 'PutTextThenResize')]
    procedure Clear_CellsWrittenOnErasedRows_LeavesUnusedCells(const Write: TCellWrite);

    [Test]
    procedure ClearLine_PartOfErasedRow_GivesOnlyThatPartTheStyle;

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_Repeated_AllocatesNoMemory(const Erase: TErase);

    [Test]
    procedure VirtualCell_RowErasedWithVisibleStyle_ReturnsBlankCellsOfThatStyle;

    [Test]
    procedure PutText_OnRowErasedWithVisibleStyle_KeepsThatStyleAroundTheText;

    [Test]
    procedure TextBeforeCursor_RowErasedWithVisibleStyle_ReturnsSpaces;

    [Test]
    procedure ScrollUp_RowErasedWithVisibleStyle_KeepsThatStyleInTheScrollback;

    [Test]
    procedure ScrollUp_ErasedRowsReturnFromFullScrollback_LeavesUnusedCells;

    [Test]
    [TestCase('PutText', 'PutText')]
    [TestCase('CombiningMark', 'CombiningMark')]
    [TestCase('InsertChars', 'InsertChars')]
    [TestCase('DeleteChars', 'DeleteChars')]
    [TestCase('EraseChars', 'EraseChars')]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('PutTextThenResize', 'PutTextThenResize')]
    procedure WriteCells_RowsErasedAtOnceOrInTwoParts_GivesTheSameCells(const Write: TCellWrite);

    [Test]
    [TestCase('ScrollUp', 'ScrollUp')]
    [TestCase('ScrollDown', 'ScrollDown')]
    [TestCase('InsertLines', 'InsertLines')]
    [TestCase('DeleteLines', 'DeleteLines')]
    procedure MoveLines_RowsErasedAtOnceOrInTwoParts_GivesTheSameCells(const Move: TLineMove);

    [Test]
    [TestCase('Wider', '5,14')]
    [TestCase('Narrower', '5,6')]
    [TestCase('MoreRows', '8,10')]
    [TestCase('FewerRows', '3,10')]
    procedure Resize_RowsErasedAtOnceOrInTwoParts_GivesTheSameCells(const NewRows: Integer; const NewCols: Integer);

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_RowsErasedWithThatStyleBefore_WritesAtMostOneMemoryPagePerRow(const Erase: TErase);

    [Test]
    [TestCase('Clear', 'Clear')]
    [TestCase('ClearLine', 'ClearLine')]
    [TestCase('EraseChars', 'EraseChars')]
    procedure Erase_OneStyleAfterAnother_WritesAtMostOneMemoryPagePerRow(const Erase: TErase);

    [Test]
    [TestCase('ScrollUp', 'ScrollUp')]
    [TestCase('ScrollDown', 'ScrollDown')]
    [TestCase('InsertLines', 'InsertLines')]
    [TestCase('DeleteLines', 'DeleteLines')]
    procedure MoveLines_RowsErasedWithVisibleStyle_WritesAtMostOneMemoryPagePerRow(const Move: TLineMove);

    [Test]
    [TestCase('StartOfRow', '0|', '|')]
    [TestCase('AfterText', '2|ab', '|')]
    [TestCase('PastWideCharacter', '5|ab'#$4E2D'c', '|')]
    [TestCase('PastEmptyCells', '7|ab'#$4E2D'c  ', '|')]
    procedure TextBeforeCursor_CursorOnRow_ReturnsTheTextLeftOfIt(const Col: Integer; const Expected: string);
  end;

implementation

uses
  Terminal4D.Testing.AllocationCounter,
  Terminal4D.Testing.WriteWatch;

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

// Row N starts with the Nth letter, so the first column shows where each row
// ended up.
procedure TTermScreenBufferTests.LabelRows;
begin
  for var Row := 0 to DefaultRows - 1 do
  begin
    const RowLabel = Chr(Ord('A') + Row);
    MoveCursor(Row, 0);
    Put(RowLabel);
  end;
  MoveCursor(0, 0);
end;

procedure TTermScreenBufferTests.MoveCursor(const Row: Integer; const Col: Integer);
begin
  const Position = TTermPosition.Create(Row, Col);
  FBuffer.MoveCursorTo(Position);
end;

procedure TTermScreenBufferTests.PutOnEveryRow(const Text: string; const TextStyle: TTermCellStyle);
begin
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    MoveCursor(Row, 0);
    FBuffer.PutText(Text, TextStyle);
  end;
  MoveCursor(0, 0);
end;

function TTermScreenBufferTests.FirstColumn: string;
begin
  Result := '';
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    const Cell = FBuffer.GetCell(TTermPosition.Create(Row, 0));
    if Cell.IsEmpty then
      Result := Result + '.'
    else
      Result := Result + Cell.Text;
  end;
end;

function TTermScreenBufferTests.ScrollbackFirstColumn: string;
begin
  const HasScrollback = (FBuffer.ScrollbackCount > 0);
  if not HasScrollback then
    Exit('-');

  Result := '';
  for var VirtualRow := 0 to FBuffer.ScrollbackCount - 1 do
  begin
    const Cell = FBuffer.VirtualCell(VirtualRow, 0);
    if Cell.IsEmpty then
      Result := Result + '.'
    else
      Result := Result + Cell.Text;
  end;
end;

procedure TTermScreenBufferTests.MoveLines(const Move: TLineMove; const Count: Integer);
begin
  case Move of
    TLineMove.ScrollUp    : FBuffer.ScrollUp(Count);
    TLineMove.ScrollDown  : FBuffer.ScrollDown(Count);
    TLineMove.InsertLines : FBuffer.InsertLines(Count);
    TLineMove.DeleteLines : FBuffer.DeleteLines(Count);
  else
    raise ENotSupportedException.CreateFmt('Unsupported line move: %d', [Ord(Move)]);
  end;
end;

// A style that differs from the default one, so a cell that got it is not an
// unused cell, with or without text.
function TTermScreenBufferTests.VisibleStyle: TTermCellStyle;
begin
  Result := TTermCellStyle.CreateDefault;
  Result.Foreground := TTermColor.CreateIndexed(1);
  Result.Background := TTermColor.CreateRGB(10, 20, 30);
  Result.Attributes := [TTermAttribute.Bold, TTermAttribute.Inverse];
end;

procedure TTermScreenBufferTests.WriteOnEveryRow(const Write: TCellWrite);
begin
  const LastCol = FBuffer.Size.Cols - 1;
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    MoveCursor(Row, 1);
    case Write of
      TCellWrite.PutText,
      TCellWrite.PutTextThenResize : FBuffer.PutText('x', VisibleStyle);
      TCellWrite.CombiningMark     : FBuffer.PutText(#$0301, VisibleStyle);
      TCellWrite.InsertChars       : FBuffer.InsertChars(1, VisibleStyle);
      TCellWrite.DeleteChars       : FBuffer.DeleteChars(1, VisibleStyle);
      TCellWrite.EraseChars        : FBuffer.EraseChars(1, VisibleStyle);
      TCellWrite.Clear             : FBuffer.Clear(VisibleStyle);
      TCellWrite.ClearLine         : FBuffer.ClearLine(Row, 0, LastCol, VisibleStyle);
    else
      raise ENotSupportedException.CreateFmt('Unsupported cell write: %d', [Ord(Write)]);
    end;
  end;

  const ResizesAfterwards = (Write = TCellWrite.PutTextThenResize);
  if ResizesAfterwards then
  begin
    const WiderSize = TTermSize.Create(DefaultRows, DefaultCols + 1);
    FBuffer.Resize(WiderSize);
  end;
end;

procedure TTermScreenBufferTests.FillScrollbackToCapacity;
begin
  while FBuffer.ScrollbackCount < TTermScreenBuffer.MaxHistory do
  begin
    FBuffer.ScrollUp(DefaultRows);
  end;
end;

function TTermScreenBufferTests.CountAllocations(const Action: TProc): Integer;
begin
  const Counter = TAllocationCounter.Create;
  try
    for var Step := 1 to Repeats do
    begin
      Action();
    end;
    Result := Counter.Allocations;
  finally
    Counter.Free;
  end;
end;

function TTermScreenBufferTests.IsUnusedCell(const Cell: TTermCell): Boolean;
begin
  const Unused = TTermCell.CreateEmpty;
  const SameText = (Cell.Text = Unused.Text);
  const SameWidth = (Cell.Width = Unused.Width);
  const SameStyle = ((Cell.Style.Foreground = Unused.Style.Foreground) and
                     (Cell.Style.Background = Unused.Style.Background) and
                     (Cell.Style.Attributes = Unused.Style.Attributes));
  Result := (SameText and SameWidth and SameStyle);
end;

function TTermScreenBufferTests.HasOnlyUnusedCells: Boolean;
begin
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    for var Col := 0 to FBuffer.Size.Cols - 1 do
    begin
      const Cell = FBuffer.GetCell(TTermPosition.Create(Row, Col));
      if not IsUnusedCell(Cell) then
        Exit(False);
    end;
  end;
  Result := True;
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

procedure TTermScreenBufferTests.ScrollUp_LabelledRows_MovesTheRegionUp(const Top: Integer; const Bottom: Integer; const Count: Integer; const ExpectedScreen: string; const ExpectedScrollback: string);
begin
  LabelRows;
  FBuffer.SetScrollRegion(Top, Bottom);

  FBuffer.ScrollUp(Count);

  Assert.AreEqual(ExpectedScreen, FirstColumn);
  Assert.AreEqual(ExpectedScrollback, ScrollbackFirstColumn);
end;

procedure TTermScreenBufferTests.ScrollDown_LabelledRows_MovesTheRegionDown(const Top: Integer; const Bottom: Integer; const Count: Integer; const ExpectedScreen: string);
begin
  LabelRows;
  FBuffer.SetScrollRegion(Top, Bottom);

  FBuffer.ScrollDown(Count);

  Assert.AreEqual(ExpectedScreen, FirstColumn);
  Assert.AreEqual(0, FBuffer.ScrollbackCount);
end;

procedure TTermScreenBufferTests.InsertLines_LabelledRows_MovesTheRowsFromTheCursorDown(const Top: Integer; const Bottom: Integer; const CursorRow: Integer; const Count: Integer; const ExpectedScreen: string);
begin
  LabelRows;
  FBuffer.SetScrollRegion(Top, Bottom);
  MoveCursor(CursorRow, 0);

  FBuffer.InsertLines(Count);

  Assert.AreEqual(ExpectedScreen, FirstColumn);
  Assert.AreEqual(0, FBuffer.ScrollbackCount);
end;

procedure TTermScreenBufferTests.DeleteLines_LabelledRows_MovesTheRowsBelowTheCursorUp(const Top: Integer; const Bottom: Integer; const CursorRow: Integer; const Count: Integer; const ExpectedScreen: string);
begin
  LabelRows;
  FBuffer.SetScrollRegion(Top, Bottom);
  MoveCursor(CursorRow, 0);

  FBuffer.DeleteLines(Count);

  Assert.AreEqual(ExpectedScreen, FirstColumn);
  Assert.AreEqual(0, FBuffer.ScrollbackCount);
end;

procedure TTermScreenBufferTests.MoveLines_StyledWideText_LeavesUnusedCells(const Move: TLineMove);
begin
  const WideText = StringOfChar(#$4E16, DefaultCols div 2);
  PutOnEveryRow(WideText, VisibleStyle);

  MoveLines(Move, CountAboveScreenHeight);

  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.MoveLines_CursorInTheMiddle_KeepsTheCursor(const Move: TLineMove);
begin
  MoveCursor(2, 3);

  MoveLines(Move, 2);

  Assert.AreEqual(2, FBuffer.Cursor.Row);
  Assert.AreEqual(3, FBuffer.Cursor.Col);
end;

procedure TTermScreenBufferTests.ScrollUp_CellsWrittenOnEmptyRows_LeavesUnusedCells(const Write: TCellWrite);
begin
  FBuffer.HistoryEnabled := False;
  FBuffer.ScrollUp(CountAboveScreenHeight);
  WriteOnEveryRow(Write);

  FBuffer.ScrollUp(CountAboveScreenHeight);

  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.ScrollUp_WrittenRowsReturnFromFullScrollback_LeavesUnusedCells;
begin
  FillScrollbackToCapacity;
  WriteOnEveryRow(TCellWrite.PutText);

  const ScrollsUntilTheRowsReturn = (TTermScreenBuffer.MaxHistory div DefaultRows) + 1;
  for var Scroll := 1 to ScrollsUntilTheRowsReturn do
  begin
    FBuffer.ScrollUp(DefaultRows);
    Assert.IsTrue(HasOnlyUnusedCells);
  end;
end;

procedure TTermScreenBufferTests.ScrollUp_HistoryDisabled_AddsNoScrollback;
begin
  LabelRows;
  FBuffer.HistoryEnabled := False;

  FBuffer.ScrollUp(2);

  Assert.AreEqual('CDE..', FirstColumn);
  Assert.AreEqual(0, FBuffer.ScrollbackCount);
end;

procedure TTermScreenBufferTests.ScrollUp_ScreenChangesAfterwards_KeepsTheScrolledLines;
begin
  LabelRows;
  FBuffer.ScrollUp(2);

  PutOnEveryRow('Z', Style);
  FBuffer.ScrollDown(CountAboveScreenHeight);
  PutOnEveryRow('Y', Style);
  FBuffer.InsertLines(1);
  FBuffer.DeleteLines(CountAboveScreenHeight);

  Assert.AreEqual('AB', ScrollbackFirstColumn);
end;

procedure TTermScreenBufferTests.ScrollUp_SeveralLinesPastHistoryCapacity_KeepsTheNewestLines;
begin
  const LinesPastCapacity = 2 * DefaultRows;
  const LinesToScroll = TTermScreenBuffer.MaxHistory + LinesPastCapacity;

  var Line := 0;
  while Line < LinesToScroll do
  begin
    for var Row := 0 to DefaultRows - 1 do
    begin
      MoveCursor(Row, 0);
      Put(Line.ToString);
      Inc(Line);
    end;
    FBuffer.ScrollUp(DefaultRows);
  end;

  const OldestLine = LinesPastCapacity.ToString;
  const NewestLine = (LinesToScroll - 1).ToString;
  Assert.AreEqual(TTermScreenBuffer.MaxHistory, FBuffer.ScrollbackCount);
  Assert.AreEqual(OldestLine, ScrollbackLine(FBuffer, 0));
  Assert.AreEqual(NewestLine, ScrollbackLine(FBuffer, TTermScreenBuffer.MaxHistory - 1));
  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.ScrollUp_WiderAfterFullScrollback_GivesRowsOfTheNewWidth;
begin
  const WiderCols = 2 * DefaultCols;
  const LastCol = WiderCols - 1;
  FillScrollbackToCapacity;
  const WiderSize = TTermSize.Create(DefaultRows, WiderCols);
  FBuffer.Resize(WiderSize);

  FBuffer.ScrollUp(DefaultRows);
  FBuffer.ScrollUp(DefaultRows);

  for var Row := 0 to DefaultRows - 1 do
  begin
    MoveCursor(Row, LastCol);
    Put('W');
    Assert.AreEqual('W', CellText(Row, LastCol));
  end;
end;

procedure TTermScreenBufferTests.MoveLines_Repeated_AllocatesNoMemory(const Move: TLineMove; const RegionTop: Integer);
begin
  LabelRows;
  FBuffer.SetScrollRegion(RegionTop, DefaultRows - 1);
  MoveCursor(RegionTop, 0);

  const Allocations = CountAllocations(
    procedure
    begin
      MoveLines(Move, CountAboveScreenHeight);
    end);

  Assert.AreEqual(0, Allocations);
end;

procedure TTermScreenBufferTests.ScrollUp_ScrollbackAtCapacity_AllocatesNoMemory;
begin
  FillScrollbackToCapacity;

  const Allocations = CountAllocations(
    procedure
    begin
      FBuffer.ScrollUp(CountAboveScreenHeight);
    end);

  Assert.AreEqual(0, Allocations);
end;

procedure TTermScreenBufferTests.LineFeed_ScrollbackAtCapacity_AllocatesNoMemory;
begin
  FillScrollbackToCapacity;
  MoveCursor(DefaultRows - 1, 0);

  const Allocations = CountAllocations(
    procedure
    begin
      FBuffer.LineFeed;
    end);

  Assert.AreEqual(0, Allocations);
end;

procedure TTermScreenBufferTests.EraseEveryRow(const Erase: TErase; const EraseStyle: TTermCellStyle);
begin
  const Cols = FBuffer.Size.Cols;
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    MoveCursor(Row, 0);
    case Erase of
      TErase.Clear      : FBuffer.Clear(EraseStyle);
      TErase.ClearLine  : FBuffer.ClearLine(Row, 0, Cols - 1, EraseStyle);
      TErase.EraseChars : FBuffer.EraseChars(Cols, EraseStyle);
    else
      raise ENotSupportedException.CreateFmt('Unsupported erase: %d', [Ord(Erase)]);
    end;
  end;
end;

function TTermScreenBufferTests.HasOnlyBlankCells(const BlankStyle: TTermCellStyle): Boolean;
begin
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    for var Col := 0 to FBuffer.Size.Cols - 1 do
    begin
      const Cell = FBuffer.GetCell(TTermPosition.Create(Row, Col));
      if not IsBlankCell(Cell, BlankStyle) then
        Exit(False);
    end;
  end;
  Result := True;
end;

function TTermScreenBufferTests.IsBlankCell(const Cell: TTermCell; const BlankStyle: TTermCellStyle): Boolean;
begin
  const IsBlank = (Cell.Text.IsEmpty and (Cell.Width = 1));
  const HasTheStyle = ((Cell.Style.Foreground = BlankStyle.Foreground) and
                       (Cell.Style.Background = BlankStyle.Background) and
                       (Cell.Style.Attributes = BlankStyle.Attributes));
  Result := (IsBlank and HasTheStyle);
end;

function TTermScreenBufferTests.ScreenCell(const Row: Integer; const Col: Integer): TTermCell;
begin
  const Position = TTermPosition.Create(Row, Col);
  Result := FBuffer.GetCell(Position);
end;

// A second style that differs from the default one and from VisibleStyle.
function TTermScreenBufferTests.OtherVisibleStyle: TTermCellStyle;
begin
  Result := TTermCellStyle.CreateDefault;
  Result.Background := TTermColor.CreateIndexed(4);
  Result.Attributes := [TTermAttribute.Underline];
end;

// Gives every cell of the screen a blank cell of EraseStyle, with one call
// for a whole row or with a call for its first cell and one for the rest.
procedure TTermScreenBufferTests.EraseRows(const RowErase: TRowErase; const EraseStyle: TTermCellStyle);
begin
  const LastCol = FBuffer.Size.Cols - 1;
  for var Row := 0 to FBuffer.Size.Rows - 1 do
  begin
    case RowErase of
      TRowErase.AtOnce:
        begin
          FBuffer.ClearLine(Row, 0, LastCol, EraseStyle);
        end;
      TRowErase.InTwoParts:
        begin
          FBuffer.ClearLine(Row, 0, 0, EraseStyle);
          FBuffer.ClearLine(Row, 1, LastCol, EraseStyle);
        end;
    else
      raise ENotSupportedException.CreateFmt('Unsupported row erase: %d', [Ord(RowErase)]);
    end;
  end;
end;

// What a new buffer holds after text on every row, an erase of every row in
// OtherVisibleStyle, and then Action.
function TTermScreenBufferTests.CellsAfterErasing(const RowErase: TRowErase; const Action: TProc): string;
begin
  FreeAndNil(FBuffer);
  const Size = TTermSize.Create(DefaultRows, DefaultCols);
  FBuffer := TTermScreenBuffer.Create(Size);
  PutOnEveryRow(RowText, Style);
  EraseRows(RowErase, OtherVisibleStyle);

  Action();

  Result := DescribeCells;
end;

// The text, width and style of every cell of the scrollback and the screen.
function TTermScreenBufferTests.DescribeCells: string;
begin
  Result := '';
  const LastVirtualRow = FBuffer.ScrollbackCount + FBuffer.Size.Rows - 1;
  for var VirtualRow := 0 to LastVirtualRow do
  begin
    for var Col := 0 to FBuffer.Size.Cols - 1 do
    begin
      const Cell = FBuffer.VirtualCell(VirtualRow, Col);
      Result := Result + DescribeCell(Cell);
    end;
    Result := Result + sLineBreak;
  end;
end;

function TTermScreenBufferTests.DescribeCell(const Cell: TTermCell): string;
begin
  const Foreground = DescribeColor(Cell.Style.Foreground);
  const Background = DescribeColor(Cell.Style.Background);
  const Attributes = Byte(Cell.Style.Attributes);
  Result := Format('[%s|%d|%s|%s|%d]', [Cell.Text, Cell.Width, Foreground, Background, Attributes]);
end;

function TTermScreenBufferTests.DescribeColor(const Color: TTermColor): string;
begin
  Result := Format('%d.%d.%d.%d.%d', [Ord(Color.Kind), Color.Index, Color.Red, Color.Green, Color.Blue]);
end;

// The memory pages that Action writes in the cells of a buffer with rows of
// ColsOfWatchedRows columns, after Prepare. The buffer lives inside the watch,
// which has to see its rows being made and released.
function TTermScreenBufferTests.CountWrittenPages(const Prepare: TProc; const Action: TProc): Integer;
begin
  FreeAndNil(FBuffer);
  const SizeWithWatchedRows = TTermSize.Create(DefaultRows, ColsOfWatchedRows);
  const Watch = TWriteWatch.Create;
  try
    FBuffer := TTermScreenBuffer.Create(SizeWithWatchedRows);
    try
      FBuffer.HistoryEnabled := False;
      Prepare();
      Watch.Reset;

      Action();

      Result := Watch.WrittenPages;
    finally
      FreeAndNil(FBuffer);
    end;
  finally
    Watch.Free;
  end;
end;

procedure TTermScreenBufferTests.Erase_StyledWideTextWithVisibleStyle_GivesEveryCellThatStyle(const Erase: TErase);
begin
  const WideText = StringOfChar(#$4E16, DefaultCols div 2);
  PutOnEveryRow(WideText, Style);

  EraseEveryRow(Erase, VisibleStyle);

  Assert.IsTrue(HasOnlyBlankCells(VisibleStyle));
end;

procedure TTermScreenBufferTests.Erase_StyledWideTextWithDefaultStyle_LeavesUnusedCells(const Erase: TErase);
begin
  const WideText = StringOfChar(#$4E16, DefaultCols div 2);
  PutOnEveryRow(WideText, VisibleStyle);

  EraseEveryRow(Erase, Style);

  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.Erase_PartOfErasedRowsHasVisibleStyle_LeavesUnusedCells(const Erase: TErase);
begin
  PutOnEveryRow('text', Style);
  EraseEveryRow(Erase, Style);
  for var Row := 0 to DefaultRows - 1 do
  begin
    FBuffer.ClearLine(Row, 2, 4, VisibleStyle);
  end;

  EraseEveryRow(Erase, Style);

  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.Erase_VisibleStyleOnErasedRows_GivesEveryCellThatStyle(const Erase: TErase);
begin
  PutOnEveryRow('text', Style);
  EraseEveryRow(Erase, Style);

  EraseEveryRow(Erase, VisibleStyle);

  Assert.IsTrue(HasOnlyBlankCells(VisibleStyle));
end;

procedure TTermScreenBufferTests.Clear_CellsWrittenOnErasedRows_LeavesUnusedCells(const Write: TCellWrite);
begin
  PutOnEveryRow('text', Style);
  FBuffer.Clear(Style);
  WriteOnEveryRow(Write);

  FBuffer.Clear(Style);

  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.ClearLine_PartOfErasedRow_GivesOnlyThatPartTheStyle;
begin
  const Red = TTermColor.CreateIndexed(1);
  var RedStyle := TTermCellStyle.CreateDefault;
  RedStyle.Background := Red;
  Put('text');
  FBuffer.ClearLine(0, 0, DefaultCols - 1, Style);

  FBuffer.ClearLine(0, 2, 4, RedStyle);

  const CellBefore = FBuffer.GetCell(TTermPosition.Create(0, 1));
  const FirstCell = FBuffer.GetCell(TTermPosition.Create(0, 2));
  const LastCell = FBuffer.GetCell(TTermPosition.Create(0, 4));
  const CellAfter = FBuffer.GetCell(TTermPosition.Create(0, 5));
  Assert.IsTrue(IsUnusedCell(CellBefore));
  Assert.IsTrue(FirstCell.Style.Background = Red);
  Assert.IsTrue(LastCell.Style.Background = Red);
  Assert.IsTrue(IsUnusedCell(CellAfter));
end;

procedure TTermScreenBufferTests.Erase_Repeated_AllocatesNoMemory(const Erase: TErase);
begin
  PutOnEveryRow('text', VisibleStyle);
  const UsedStyle = VisibleStyle;

  const Allocations = CountAllocations(
    procedure
    begin
      EraseEveryRow(Erase, UsedStyle);
    end);

  Assert.AreEqual(0, Allocations);
end;

procedure TTermScreenBufferTests.VirtualCell_RowErasedWithVisibleStyle_ReturnsBlankCellsOfThatStyle;
begin
  Put(RowText);

  FBuffer.ClearLine(0, 0, DefaultCols - 1, VisibleStyle);

  for var Col := 0 to DefaultCols - 1 do
  begin
    const Cell = FBuffer.VirtualCell(0, Col);
    Assert.IsTrue(IsBlankCell(Cell, VisibleStyle));
  end;
  const CellPastTheRow = FBuffer.VirtualCell(0, DefaultCols);
  Assert.IsTrue(IsUnusedCell(CellPastTheRow));
end;

procedure TTermScreenBufferTests.PutText_OnRowErasedWithVisibleStyle_KeepsThatStyleAroundTheText;
begin
  Put(RowText);
  FBuffer.ClearLine(0, 0, DefaultCols - 1, VisibleStyle);
  MoveCursor(0, 1);

  Put('x');

  const CellBefore = ScreenCell(0, 0);
  const WrittenCell = ScreenCell(0, 1);
  const CellAfter = ScreenCell(0, 2);
  const LastCell = ScreenCell(0, DefaultCols - 1);
  Assert.IsTrue(IsBlankCell(CellBefore, VisibleStyle));
  Assert.AreEqual('x', WrittenCell.Text);
  Assert.IsTrue(WrittenCell.Style.Background = Style.Background);
  Assert.IsTrue(IsBlankCell(CellAfter, VisibleStyle));
  Assert.IsTrue(IsBlankCell(LastCell, VisibleStyle));
end;

procedure TTermScreenBufferTests.TextBeforeCursor_RowErasedWithVisibleStyle_ReturnsSpaces;
begin
  Put(RowText);
  FBuffer.ClearLine(0, 0, DefaultCols - 1, VisibleStyle);
  MoveCursor(0, 3);

  const Actual = FBuffer.TextBeforeCursor;

  Assert.AreEqual('   ', Actual);
end;

procedure TTermScreenBufferTests.ScrollUp_RowErasedWithVisibleStyle_KeepsThatStyleInTheScrollback;
begin
  LabelRows;
  FBuffer.ClearLine(0, 0, DefaultCols - 1, VisibleStyle);

  FBuffer.ScrollUp(1);
  FBuffer.Clear(Style);

  Assert.AreEqual(1, FBuffer.ScrollbackCount);
  for var Col := 0 to DefaultCols - 1 do
  begin
    const ScrolledCell = FBuffer.VirtualCell(0, Col);
    Assert.IsTrue(IsBlankCell(ScrolledCell, VisibleStyle));
  end;
  Assert.IsTrue(HasOnlyUnusedCells);
end;

procedure TTermScreenBufferTests.ScrollUp_ErasedRowsReturnFromFullScrollback_LeavesUnusedCells;
begin
  FillScrollbackToCapacity;
  PutOnEveryRow(RowText, Style);
  FBuffer.Clear(VisibleStyle);

  const ScrollsUntilTheRowsReturn = (TTermScreenBuffer.MaxHistory div DefaultRows) + 1;
  for var Scroll := 1 to ScrollsUntilTheRowsReturn do
  begin
    FBuffer.ScrollUp(DefaultRows);
    Assert.IsTrue(HasOnlyUnusedCells);
  end;
end;

procedure TTermScreenBufferTests.WriteCells_RowsErasedAtOnceOrInTwoParts_GivesTheSameCells(const Write: TCellWrite);
begin
  const WriteCells: TProc =
    procedure
    begin
      WriteOnEveryRow(Write);
    end;

  const Expected = CellsAfterErasing(TRowErase.InTwoParts, WriteCells);
  const Actual = CellsAfterErasing(TRowErase.AtOnce, WriteCells);

  Assert.AreEqual(Expected, Actual);
end;

procedure TTermScreenBufferTests.MoveLines_RowsErasedAtOnceOrInTwoParts_GivesTheSameCells(const Move: TLineMove);
begin
  const MoveTwoLinesAndWrite: TProc =
    procedure
    begin
      MoveCursor(1, 0);
      MoveLines(Move, 2);
      Put('z');
    end;

  const Expected = CellsAfterErasing(TRowErase.InTwoParts, MoveTwoLinesAndWrite);
  const Actual = CellsAfterErasing(TRowErase.AtOnce, MoveTwoLinesAndWrite);

  Assert.AreEqual(Expected, Actual);
end;

procedure TTermScreenBufferTests.Resize_RowsErasedAtOnceOrInTwoParts_GivesTheSameCells(const NewRows: Integer; const NewCols: Integer);
begin
  const NewSize = TTermSize.Create(NewRows, NewCols);
  const ScrollAndResize: TProc =
    procedure
    begin
      FBuffer.ScrollUp(2);
      FBuffer.Resize(NewSize);
    end;

  const Expected = CellsAfterErasing(TRowErase.InTwoParts, ScrollAndResize);
  const Actual = CellsAfterErasing(TRowErase.AtOnce, ScrollAndResize);

  Assert.AreEqual(Expected, Actual);
end;

// The cells of a row of ColsOfWatchedRows columns span several pages. The
// first of them also holds the reference count of the cells and the style of
// a blank row, so that page may get written.
procedure TTermScreenBufferTests.AssertAtMostOnePagePerRow(const WrittenPages: Integer);
begin
  const StaysWithinOnePagePerRow = (WrittenPages <= DefaultRows);
  const PagesWritten = Format('%d pages written for %d rows', [WrittenPages, DefaultRows]);
  Assert.IsTrue(StaysWithinOnePagePerRow, PagesWritten);
end;

procedure TTermScreenBufferTests.Erase_RowsErasedWithThatStyleBefore_WritesAtMostOneMemoryPagePerRow(const Erase: TErase);
begin
  const UsedStyle = VisibleStyle;
  const DefaultStyle = Style;
  const FillAndEraseTheRows: TProc =
    procedure
    begin
      PutOnEveryRow(RowText, DefaultStyle);
      EraseEveryRow(Erase, UsedStyle);
    end;
  const EraseWithTheStyle: TProc =
    procedure
    begin
      EraseEveryRow(Erase, UsedStyle);
    end;

  const WrittenPages = CountWrittenPages(FillAndEraseTheRows, EraseWithTheStyle);

  AssertAtMostOnePagePerRow(WrittenPages);
end;

procedure TTermScreenBufferTests.Erase_OneStyleAfterAnother_WritesAtMostOneMemoryPagePerRow(const Erase: TErase);
begin
  const FirstStyle = VisibleStyle;
  const SecondStyle = OtherVisibleStyle;
  const DefaultStyle = Style;
  const FillTheRows: TProc =
    procedure
    begin
      PutOnEveryRow(RowText, DefaultStyle);
    end;
  const EraseWithEachStyle: TProc =
    procedure
    begin
      EraseEveryRow(Erase, FirstStyle);
      EraseEveryRow(Erase, SecondStyle);
      EraseEveryRow(Erase, DefaultStyle);
    end;

  const WrittenPages = CountWrittenPages(FillTheRows, EraseWithEachStyle);

  AssertAtMostOnePagePerRow(WrittenPages);
end;

procedure TTermScreenBufferTests.MoveLines_RowsErasedWithVisibleStyle_WritesAtMostOneMemoryPagePerRow(const Move: TLineMove);
begin
  const UsedStyle = VisibleStyle;
  const FillAndEraseTheRows: TProc =
    procedure
    begin
      PutOnEveryRow(RowText, UsedStyle);
      FBuffer.Clear(UsedStyle);
    end;
  const MoveEveryLine: TProc =
    procedure
    begin
      MoveLines(Move, CountAboveScreenHeight);
    end;

  const WrittenPages = CountWrittenPages(FillAndEraseTheRows, MoveEveryLine);

  AssertAtMostOnePagePerRow(WrittenPages);
end;

procedure TTermScreenBufferTests.TextBeforeCursor_CursorOnRow_ReturnsTheTextLeftOfIt(const Col: Integer; const Expected: string);
begin
  Put('ab'#$4E2D'c');
  FBuffer.MoveCursorTo(TTermPosition.Create(0, Col));

  const Actual = FBuffer.TextBeforeCursor;

  Assert.AreEqual(Expected, Actual);
end;

end.
