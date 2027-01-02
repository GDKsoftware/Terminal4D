unit Terminal4D.Core.Parser.Tests;

{$SCOPEDENUMS ON}

interface

uses
  DUnitX.TestFramework,
  Terminal4D.Core.Defines,
  Terminal4D.Core.ScreenBuffer,
  Terminal4D.Core.Emulator,
  Terminal4D.Core.Parser;

type
  [TestFixture]
  TTermParserTests = class
  private const
    Esc = #27;
    Rows = 5;
    Cols = 10;
    EraseDisplayInRed = Esc + '[41m' + Esc + '[2J';
    RedCellsExceptBottomRow = '##########/##########/##########/##########/..........';

  private
    FEmulator: TTermEmulator;
    FParser: TTermParser;

    function Buffer: TTermScreenBuffer;
    function CellText(const Row: Integer; const Col: Integer): string;
    function CellStyle(const Row: Integer; const Col: Integer): TTermCellStyle;
    function LabelledRows: string;
    function FirstColumn: string;
    function FilledScreen: string;
    function CellMap: string;
    function CountAnswers(const Queries: string): Integer;
    function DeviceAttributeQueries(const Count: Integer): string;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Process_PlainText_WritesToBuffer;

    [Test]
    procedure Process_CrLf_MovesCursorToStartOfNextLine;

    [Test]
    procedure Process_Backspace_MovesCursorLeft;

    [Test]
    procedure Process_CursorPosition_MovesCursorOneBased;

    [Test]
    procedure Process_CursorUpBeyondTop_ClampsAtTopRow;

    [Test]
    procedure Process_CursorForward_MovesCursorRight;

    [Test]
    procedure Process_CursorHorizontalAbsolute_MovesToColumn;

    [Test]
    procedure Process_EraseEntireLine_ClearsRow;

    [Test]
    procedure Process_EraseDisplayAll_ClearsBuffer;

    [Test]
    procedure Process_SgrRed_SetsIndexedForeground;

    [Test]
    procedure Process_SgrReset_RestoresDefaultStyle;

    [Test]
    procedure Process_Sgr256Color_SetsIndexedForeground;

    [Test]
    procedure Process_SgrTrueColor_SetsRGBForeground;

    [Test]
    procedure Process_OscTitleSequence_IsIgnored;

    [Test]
    procedure Process_OscWithStringTerminator_IsIgnored;

    [Test]
    procedure Process_CharsetDesignation_IsIgnored;

    [Test]
    procedure Process_SplitAcrossCalls_ParsesSequenceCorrectly;

    [Test]
    procedure Process_AlternateScreen_SwitchesAndRestores;

    [Test]
    procedure Process_HideCursor_ClearsCursorVisible;

    [Test]
    procedure Process_ScrollRegionAndLineFeed_ScrollsRegionOnly;

    [Test]
    procedure Process_InsertLine_ShiftsRowsDown;

    [Test]
    procedure Process_DeleteChars_ShiftsCellsLeft;

    [Test]
    procedure Process_SaveAndRestoreCursor_ReturnsToSavedPosition;

    [Test]
    procedure Process_ReverseIndexAtTop_ScrollsDown;

    [Test]
    procedure Process_DeviceStatusReport_RespondsWithCursorPosition;

    [Test]
    procedure Process_BracketedPasteEnable_SetsFlag;

    [Test]
    procedure Process_OscBackgroundQueryWithBell_RespondsWithColor;

    [Test]
    procedure Process_OscForegroundQueryWithStringTerminator_RespondsWithColor;

    [Test]
    procedure Process_OscColorQueryWithoutHandler_SendsNoResponse;

    [Test]
    procedure Process_ColorSchemeQuery_ReportsDarkScheme;

    [Test]
    procedure SetColorScheme_WithNotifyEnabled_SendsUnsolicitedReport;

    [Test]
    procedure SetColorScheme_WithoutNotify_SendsNothing;

    [Test]
    procedure Process_OversizedCsiSequence_IsDiscarded;

    [Test]
    procedure Process_HugeCursorForward_ClampsAtLastColumn;

    [Test]
    procedure Process_CursorForwardBeyondInt64_ClampsAtLastColumn;

    [Test]
    procedure Process_HugeScrollUpCount_ScrollsRegionOnce;

    [Test]
    [TestCase('ScrollUpDefault', '[S,BCDE.')]
    [TestCase('ScrollUpZero', '[0S,BCDE.')]
    [TestCase('ScrollUpTwo', '[2S,CDE..')]
    [TestCase('ScrollUpAboveHeight', '[999S,.....')]
    [TestCase('ScrollDownDefault', '[T,.ABCD')]
    [TestCase('ScrollDownTwo', '[2T,..ABC')]
    [TestCase('ScrollDownAboveHeight', '[999T,.....')]
    [TestCase('InsertLineDefault', '[L,A.BCD')]
    [TestCase('InsertLineTwo', '[2L,A..BC')]
    [TestCase('InsertLineAboveHeight', '[999L,A....')]
    [TestCase('DeleteLineDefault', '[M,ACDE.')]
    [TestCase('DeleteLineTwo', '[2M,ADE..')]
    [TestCase('DeleteLineAboveHeight', '[999M,A....')]
    procedure Process_LineMoveWithCursorOnSecondRow_MovesTheRows(const Sequence: string; const ExpectedScreen: string);

    [Test]
    [TestCase('ScrollUp', '[S,ACD.E')]
    [TestCase('ScrollDown', '[T,A.BCE')]
    [TestCase('InsertLine', '[L,AB.CE')]
    [TestCase('DeleteLine', '[M,ABD.E')]
    procedure Process_LineMoveInScrollRegion_LeavesTheRowsOutsideIt(const Sequence: string; const ExpectedScreen: string);

    [Test]
    procedure Process_ScrollUpOnAlternateScreen_AddsNoScrollback;

    [Test]
    [TestCase('EraseDisplayBelow', '[J,XXXXXXXXXX/XXXXXXXXXX/XXX#######/##########/##########')]
    [TestCase('EraseDisplayAbove', '[1J,##########/##########/####XXXXXX/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseDisplayAll', '[2J,##########/##########/##########/##########/##########')]
    [TestCase('EraseLineToEnd', '[K,XXXXXXXXXX/XXXXXXXXXX/XXX#######/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseLineToStart', '[1K,XXXXXXXXXX/XXXXXXXXXX/####XXXXXX/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseLineAll', '[2K,XXXXXXXXXX/XXXXXXXXXX/##########/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseTwoChars', '[2X,XXXXXXXXXX/XXXXXXXXXX/XXX##XXXXX/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseCharsPastTheEnd', '[999X,XXXXXXXXXX/XXXXXXXXXX/XXX#######/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('InsertTwoChars', '[2@,XXXXXXXXXX/XXXXXXXXXX/XXX##XXXXX/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('DeleteTwoChars', '[2P,XXXXXXXXXX/XXXXXXXXXX/XXXXXXXX##/XXXXXXXXXX/XXXXXXXXXX')]
    procedure Process_EraseWithBackgroundColour_GivesTheErasedCellsThatColour(const Sequence: string; const ExpectedCells: string);

    [Test]
    [TestCase('EraseDisplayBelow', '[J,XXXXXXXXXX/XXXXXXXXXX/XXX......./........../..........')]
    [TestCase('EraseDisplayAbove', '[1J,........../........../....XXXXXX/XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseDisplayAll', '[2J,........../........../........../........../..........')]
    [TestCase('EraseLineAll', '[2K,XXXXXXXXXX/XXXXXXXXXX/........../XXXXXXXXXX/XXXXXXXXXX')]
    [TestCase('EraseCharsPastTheEnd', '[999X,XXXXXXXXXX/XXXXXXXXXX/XXX......./XXXXXXXXXX/XXXXXXXXXX')]
    procedure Process_EraseWithDefaultColours_LeavesEmptyCells(const Sequence: string; const ExpectedCells: string);

    [Test]
    procedure Process_EraseDisplayAfterColouredErase_LeavesEmptyCells;

    [Test]
    procedure Process_TextOnErasedDisplay_ShowsTheText;

    [Test]
    procedure Process_TextOnColouredErasedDisplay_KeepsTheColourAroundTheText;

    [Test]
    [TestCase('ScrollUp', '[S,##########/##########/##########/##########/..........')]
    [TestCase('ScrollDown', '[T,........../##########/##########/##########/##########')]
    [TestCase('InsertLine', '[L,##########/##########/........../##########/##########')]
    [TestCase('DeleteLine', '[M,##########/##########/##########/##########/..........')]
    procedure Process_LineMoveOnColouredErasedDisplay_AddsEmptyRows(const Sequence: string; const ExpectedCells: string);

    [Test]
    procedure Process_LineFeedOnColouredErasedDisplay_KeepsTheColourInTheScrollback;

    [Test]
    procedure Process_EraseDisplayWithAttributes_GivesTheCellsThoseAttributes;

    [Test]
    procedure Process_ColouredEraseOnAlternateScreen_LeavesThePrimaryScreen;

    [Test]
    procedure Process_Sgr256ColorOutOfRange_IsIgnored;

    [Test]
    procedure Process_SgrTrueColorOutOfRange_IsIgnored;

    [Test]
    procedure Process_MaxAnswersInOneCall_AnswersEachQuery;

    [Test]
    procedure Process_MoreQueriesThanMaxAnswers_IgnoresTheRest;

    [Test]
    procedure Process_NextCallAfterMaxAnswers_AnswersAgain;

    [Test]
    procedure SetColorScheme_AfterMaxAnswers_StillSendsTheReport;
  end;

implementation

uses
  System.SysUtils;

procedure TTermParserTests.Setup;
begin
  FEmulator := TTermEmulator.Create(TTermSize.Create(Rows, Cols));
  FParser := TTermParser.Create(FEmulator);
end;

procedure TTermParserTests.TearDown;
begin
  FParser.Free;
  FParser := nil;
  FEmulator.Free;
  FEmulator := nil;
end;

function TTermParserTests.CountAnswers(const Queries: string): Integer;
begin
  var Answers := 0;
  FParser.OnRespond := procedure(Reply: string)
    begin
      Inc(Answers);
    end;

  FParser.Process(Queries);

  Result := Answers;
end;

function TTermParserTests.DeviceAttributeQueries(const Count: Integer): string;
begin
  const Query = Esc + '[c';
  Result := '';
  for var Index := 1 to Count do
  begin
    Result := Result + Query;
  end;
end;

function TTermParserTests.Buffer: TTermScreenBuffer;
begin
  Result := FEmulator.ActiveBuffer;
end;

function TTermParserTests.CellText(const Row: Integer; const Col: Integer): string;
begin
  Result := Buffer.GetCell(TTermPosition.Create(Row, Col)).Text;
end;

function TTermParserTests.CellStyle(const Row: Integer; const Col: Integer): TTermCellStyle;
begin
  Result := Buffer.GetCell(TTermPosition.Create(Row, Col)).Style;
end;

// Text that puts the Nth letter on row N, so the first column shows where
// each row ended up.
function TTermParserTests.LabelledRows: string;
begin
  Result := Esc + '[H';
  for var Row := 0 to Rows - 1 do
  begin
    const RowLabel = Chr(Ord('A') + Row);
    Result := Result + Format('%s[%d;1H%s', [Esc, Row + 1, RowLabel]);
  end;
end;

function TTermParserTests.FirstColumn: string;
begin
  Result := '';
  for var Row := 0 to Rows - 1 do
  begin
    const Text = CellText(Row, 0);
    if Text.IsEmpty then
      Result := Result + '.'
    else
      Result := Result + Text;
  end;
end;

// Text that puts an X in every cell and leaves the cursor on the fourth cell
// of the third row.
function TTermParserTests.FilledScreen: string;
begin
  const FullRow = StringOfChar('X', Cols);
  Result := '';
  for var Row := 0 to Rows - 1 do
  begin
    Result := Result + Format('%s[%d;1H%s', [Esc, Row + 1, FullRow]);
  end;
  Result := Result + Esc + '[3;4H';
end;

// One character per cell, rows separated by a slash: the text of the cell, a
// dot for a cell without text, and # for a cell without text that has the
// red background.
function TTermParserTests.CellMap: string;
begin
  const Red = TTermColor.CreateIndexed(1);
  Result := '';
  for var Row := 0 to Rows - 1 do
  begin
    const StartsNewRow = (Row > 0);
    if StartsNewRow then
      Result := Result + '/';

    for var Col := 0 to Cols - 1 do
    begin
      const Text = CellText(Row, Col);
      const Background = CellStyle(Row, Col).Background;
      const HasRedBackground = (Background = Red);
      if not Text.IsEmpty then
        Result := Result + Text
      else if HasRedBackground then
        Result := Result + '#'
      else
        Result := Result + '.';
    end;
  end;
end;

procedure TTermParserTests.Process_PlainText_WritesToBuffer;
begin
  FParser.Process('Hi');

  Assert.AreEqual('H', CellText(0, 0));
  Assert.AreEqual('i', CellText(0, 1));
end;

procedure TTermParserTests.Process_CrLf_MovesCursorToStartOfNextLine;
begin
  FParser.Process('AB'#13#10'C');

  Assert.AreEqual('C', CellText(1, 0));
  Assert.AreEqual(1, Buffer.Cursor.Row);
  Assert.AreEqual(1, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_Backspace_MovesCursorLeft;
begin
  FParser.Process('AB'#8);

  Assert.AreEqual(1, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_CursorPosition_MovesCursorOneBased;
begin
  FParser.Process(Esc + '[3;5H');

  Assert.AreEqual(2, Buffer.Cursor.Row);
  Assert.AreEqual(4, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_CursorUpBeyondTop_ClampsAtTopRow;
begin
  FParser.Process(Esc + '[10A');

  Assert.AreEqual(0, Buffer.Cursor.Row);
end;

procedure TTermParserTests.Process_CursorForward_MovesCursorRight;
begin
  FParser.Process(Esc + '[3C');

  Assert.AreEqual(3, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_CursorHorizontalAbsolute_MovesToColumn;
begin
  FParser.Process(Esc + '[5G');

  Assert.AreEqual(4, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_EraseEntireLine_ClearsRow;
begin
  FParser.Process('ABCDE' + Esc + '[2K');

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('', CellText(0, 4));
end;

procedure TTermParserTests.Process_EraseDisplayAll_ClearsBuffer;
begin
  FParser.Process('ABC'#13#10'DEF' + Esc + '[2J');

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('', CellText(1, 0));
end;

procedure TTermParserTests.Process_SgrRed_SetsIndexedForeground;
begin
  FParser.Process(Esc + '[31mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateIndexed(1));
end;

procedure TTermParserTests.Process_SgrReset_RestoresDefaultStyle;
begin
  FParser.Process(Esc + '[1;31m' + Esc + '[0mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateDefault);
  Assert.IsTrue(CellStyle(0, 0).Attributes = []);
end;

procedure TTermParserTests.Process_Sgr256Color_SetsIndexedForeground;
begin
  FParser.Process(Esc + '[38;5;196mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateIndexed(196));
end;

procedure TTermParserTests.Process_SgrTrueColor_SetsRGBForeground;
begin
  FParser.Process(Esc + '[38;2;255;128;0mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateRGB(255, 128, 0));
end;

procedure TTermParserTests.Process_OscTitleSequence_IsIgnored;
begin
  FParser.Process(Esc + ']0;window title'#7'A');

  Assert.AreEqual('A', CellText(0, 0));
end;

procedure TTermParserTests.Process_OscWithStringTerminator_IsIgnored;
begin
  FParser.Process(Esc + ']0;title' + Esc + '\A');

  Assert.AreEqual('A', CellText(0, 0));
end;

procedure TTermParserTests.Process_CharsetDesignation_IsIgnored;
begin
  FParser.Process(Esc + '(0A');

  Assert.AreEqual('A', CellText(0, 0));
end;

procedure TTermParserTests.Process_SplitAcrossCalls_ParsesSequenceCorrectly;
begin
  FParser.Process(Esc + '[3');
  FParser.Process('1mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateIndexed(1));
end;

procedure TTermParserTests.Process_AlternateScreen_SwitchesAndRestores;
begin
  FParser.Process('primary');
  FParser.Process(Esc + '[?1049h');
  Assert.IsTrue(FEmulator.UsingAlternate);
  Assert.AreEqual('', CellText(0, 0), 'Alternate buffer starts empty');

  FParser.Process(Esc + '[?1049l');
  Assert.IsFalse(FEmulator.UsingAlternate);
  Assert.AreEqual('p', CellText(0, 0), 'Primary content restored');
end;

procedure TTermParserTests.Process_HideCursor_ClearsCursorVisible;
begin
  FParser.Process(Esc + '[?25l');
  Assert.IsFalse(FEmulator.CursorVisible);

  FParser.Process(Esc + '[?25h');
  Assert.IsTrue(FEmulator.CursorVisible);
end;

procedure TTermParserTests.Process_ScrollRegionAndLineFeed_ScrollsRegionOnly;
begin
  FParser.Process(Esc + '[1;1HR0');
  FParser.Process(Esc + '[2;1HR1');
  FParser.Process(Esc + '[3;1HR2');

  FParser.Process(Esc + '[2;3r');
  FParser.Process(Esc + '[3;1H');
  FParser.Process(#10);

  Assert.AreEqual('R', CellText(0, 0), 'Row above region unchanged');
  Assert.AreEqual('R', CellText(1, 0), 'Region scrolled');
  Assert.AreEqual('2', CellText(1, 1));
end;

procedure TTermParserTests.Process_InsertLine_ShiftsRowsDown;
begin
  FParser.Process(Esc + '[1;1HAA');
  FParser.Process(Esc + '[2;1HBB');
  FParser.Process(Esc + '[1;1H');
  FParser.Process(Esc + '[L');

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('A', CellText(1, 0));
  Assert.AreEqual('B', CellText(2, 0));
end;

procedure TTermParserTests.Process_DeleteChars_ShiftsCellsLeft;
begin
  FParser.Process('ABC');
  FParser.Process(Esc + '[1;1H');
  FParser.Process(Esc + '[P');

  Assert.AreEqual('B', CellText(0, 0));
  Assert.AreEqual('C', CellText(0, 1));
end;

procedure TTermParserTests.Process_SaveAndRestoreCursor_ReturnsToSavedPosition;
begin
  FParser.Process(Esc + '[2;3H');
  FParser.Process(Esc + '7');
  FParser.Process(Esc + '[5;5H');
  FParser.Process(Esc + '8');

  Assert.AreEqual(1, Buffer.Cursor.Row);
  Assert.AreEqual(2, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_ReverseIndexAtTop_ScrollsDown;
begin
  FParser.Process('TOP');
  FParser.Process(Esc + '[1;1H');
  FParser.Process(Esc + 'M');

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual('T', CellText(1, 0));
end;

procedure TTermParserTests.Process_DeviceStatusReport_RespondsWithCursorPosition;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;

  FParser.Process(Esc + '[3;5H');
  FParser.Process(Esc + '[6n');

  Assert.AreEqual(Esc + '[3;5R', Response);
end;

procedure TTermParserTests.Process_OscBackgroundQueryWithBell_RespondsWithColor;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;
  FParser.OnColorQuery := function(const ColorIndex: Integer; out Color: Cardinal): Boolean
    begin
      Color := $000C0C0C;
      Result := (ColorIndex = 11);
    end;

  FParser.Process(Esc + ']11;?' + #7);

  Assert.AreEqual(Esc + ']11;rgb:0c0c/0c0c/0c0c' + #7, Response);
end;

procedure TTermParserTests.Process_OscForegroundQueryWithStringTerminator_RespondsWithColor;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;
  FParser.OnColorQuery := function(const ColorIndex: Integer; out Color: Cardinal): Boolean
    begin
      Color := $00332211;
      Result := (ColorIndex = 10);
    end;

  FParser.Process(Esc + ']10;?' + Esc + '\');

  Assert.AreEqual(Esc + ']10;rgb:1111/2222/3333' + Esc + '\', Response);
end;

procedure TTermParserTests.Process_OscColorQueryWithoutHandler_SendsNoResponse;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;

  FParser.Process(Esc + ']11;?' + #7);

  Assert.AreEqual('', Response);
end;

procedure TTermParserTests.Process_ColorSchemeQuery_ReportsDarkScheme;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;

  FParser.Process(Esc + '[?996n');

  Assert.AreEqual(Esc + '[?997;1n', Response);
end;

procedure TTermParserTests.SetColorScheme_WithNotifyEnabled_SendsUnsolicitedReport;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;

  FParser.Process(Esc + '[?2031h');
  FParser.SetColorScheme(False);

  Assert.AreEqual(Esc + '[?997;2n', Response);
  Assert.IsFalse(FParser.ColorSchemeIsDark);
end;

procedure TTermParserTests.SetColorScheme_WithoutNotify_SendsNothing;
begin
  var Response := '';
  FParser.OnRespond := procedure(Data: string)
    begin
      Response := Data;
    end;

  FParser.SetColorScheme(False);

  Assert.AreEqual('', Response);
  Assert.IsFalse(FParser.ColorSchemeIsDark);
end;

procedure TTermParserTests.Process_BracketedPasteEnable_SetsFlag;
begin
  FParser.Process(Esc + '[?2004h');

  Assert.IsTrue(FParser.BracketedPaste);
end;

procedure TTermParserTests.Process_OversizedCsiSequence_IsDiscarded;
begin
  const OversizedParams = StringOfChar('1', 10000);
  const Sequence = Format('%s[%smA', [Esc, OversizedParams]);

  FParser.Process(Sequence);

  Assert.AreEqual('A', CellText(0, 0));
  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateDefault);
end;

procedure TTermParserTests.Process_HugeCursorForward_ClampsAtLastColumn;
begin
  FParser.Process(Esc + '[2147483647C');

  Assert.AreEqual(Cols - 1, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_CursorForwardBeyondInt64_ClampsAtLastColumn;
begin
  const Count = StringOfChar('9', 25);
  const Sequence = Format('%s[%sC', [Esc, Count]);

  FParser.Process(Sequence);

  Assert.AreEqual(Cols - 1, Buffer.Cursor.Col);
end;

procedure TTermParserTests.Process_HugeScrollUpCount_ScrollsRegionOnce;
begin
  FParser.Process('A');

  FParser.Process(Esc + '[999999999S');

  Assert.AreEqual('', CellText(0, 0));
  Assert.AreEqual(Rows, Buffer.ScrollbackCount);
end;

procedure TTermParserTests.Process_LineMoveWithCursorOnSecondRow_MovesTheRows(const Sequence: string; const ExpectedScreen: string);
begin
  FParser.Process(LabelledRows);
  FParser.Process(Esc + '[2;1H');

  FParser.Process(Esc + Sequence);

  Assert.AreEqual(ExpectedScreen, FirstColumn);
end;

procedure TTermParserTests.Process_LineMoveInScrollRegion_LeavesTheRowsOutsideIt(const Sequence: string; const ExpectedScreen: string);
begin
  FParser.Process(LabelledRows);
  FParser.Process(Esc + '[2;4r');
  FParser.Process(Esc + '[3;1H');

  FParser.Process(Esc + Sequence);

  Assert.AreEqual(ExpectedScreen, FirstColumn);
  Assert.AreEqual(0, Buffer.ScrollbackCount);
end;

procedure TTermParserTests.Process_ScrollUpOnAlternateScreen_AddsNoScrollback;
begin
  FParser.Process(LabelledRows);
  FParser.Process(Esc + '[?1049h');
  FParser.Process(LabelledRows);

  FParser.Process(Esc + '[2S');

  Assert.AreEqual('CDE..', FirstColumn);
  Assert.AreEqual(0, FEmulator.AlternateBuffer.ScrollbackCount);
  Assert.AreEqual(0, FEmulator.PrimaryBuffer.ScrollbackCount);

  FParser.Process(Esc + '[?1049l');
  Assert.AreEqual('ABCDE', FirstColumn, 'Primary content restored');
end;

procedure TTermParserTests.Process_EraseWithBackgroundColour_GivesTheErasedCellsThatColour(const Sequence: string; const ExpectedCells: string);
begin
  FParser.Process(FilledScreen);
  FParser.Process(Esc + '[41m');

  FParser.Process(Esc + Sequence);

  Assert.AreEqual(ExpectedCells, CellMap);
end;

procedure TTermParserTests.Process_EraseWithDefaultColours_LeavesEmptyCells(const Sequence: string; const ExpectedCells: string);
begin
  FParser.Process(FilledScreen);

  FParser.Process(Esc + Sequence);

  Assert.AreEqual(ExpectedCells, CellMap);
end;

procedure TTermParserTests.Process_EraseDisplayAfterColouredErase_LeavesEmptyCells;
begin
  FParser.Process(FilledScreen);
  FParser.Process(Esc + '[2J');
  FParser.Process(Esc + '[41m' + Esc + '[K');
  Assert.AreEqual('........../........../...#######/........../..........', CellMap);

  FParser.Process(Esc + '[m' + Esc + '[2J');

  Assert.AreEqual('........../........../........../........../..........', CellMap);
end;

procedure TTermParserTests.Process_TextOnErasedDisplay_ShowsTheText;
begin
  FParser.Process(FilledScreen);
  FParser.Process(Esc + '[2J');

  FParser.Process('AB');
  Assert.AreEqual('........../........../...AB...../........../..........', CellMap);

  FParser.Process(Esc + '[2J');
  Assert.AreEqual('........../........../........../........../..........', CellMap);
end;

procedure TTermParserTests.Process_TextOnColouredErasedDisplay_KeepsTheColourAroundTheText;
begin
  FParser.Process(FilledScreen);
  FParser.Process(EraseDisplayInRed);

  FParser.Process('AB');
  Assert.AreEqual('##########/##########/###AB#####/##########/##########', CellMap);

  FParser.Process(Esc + '[m' + Esc + '[K');
  Assert.AreEqual('##########/##########/###AB...../##########/##########', CellMap);
end;

procedure TTermParserTests.Process_LineMoveOnColouredErasedDisplay_AddsEmptyRows(const Sequence: string; const ExpectedCells: string);
begin
  FParser.Process(FilledScreen);
  FParser.Process(EraseDisplayInRed);

  FParser.Process(Esc + Sequence);

  Assert.AreEqual(ExpectedCells, CellMap);
end;

procedure TTermParserTests.Process_LineFeedOnColouredErasedDisplay_KeepsTheColourInTheScrollback;
begin
  const Red = TTermColor.CreateIndexed(1);
  FParser.Process(FilledScreen);
  FParser.Process(EraseDisplayInRed);

  const LineFeedOnBottomRow = Format('%s[%d;1H'#10, [Esc, Rows]);
  FParser.Process(LineFeedOnBottomRow);

  Assert.AreEqual(1, Buffer.ScrollbackCount);
  for var Col := 0 to Cols - 1 do
  begin
    const ScrolledCell = Buffer.VirtualCell(0, Col);
    Assert.IsTrue(ScrolledCell.Text.IsEmpty);
    Assert.IsTrue(ScrolledCell.Style.Background = Red);
  end;
  Assert.AreEqual(RedCellsExceptBottomRow, CellMap);
end;

procedure TTermParserTests.Process_EraseDisplayWithAttributes_GivesTheCellsThoseAttributes;
begin
  FParser.Process(FilledScreen);

  FParser.Process(Esc + '[1;7;32m' + Esc + '[2J');

  const ErasedStyle = CellStyle(Rows - 1, Cols - 1);
  Assert.IsTrue(ErasedStyle.Attributes = [TTermAttribute.Bold, TTermAttribute.Inverse]);
  Assert.IsTrue(ErasedStyle.Foreground = TTermColor.CreateIndexed(2));
  Assert.IsTrue(ErasedStyle.Background = TTermColor.CreateDefault);
  Assert.AreEqual('', CellText(Rows - 1, Cols - 1));
end;

procedure TTermParserTests.Process_ColouredEraseOnAlternateScreen_LeavesThePrimaryScreen;
begin
  FParser.Process(FilledScreen);
  FParser.Process(Esc + '[?1049h');

  FParser.Process(EraseDisplayInRed);
  Assert.AreEqual('##########/##########/##########/##########/##########', CellMap);

  FParser.Process(Esc + '[?1049l');
  Assert.AreEqual('XXXXXXXXXX/XXXXXXXXXX/XXXXXXXXXX/XXXXXXXXXX/XXXXXXXXXX', CellMap);
end;

procedure TTermParserTests.Process_Sgr256ColorOutOfRange_IsIgnored;
begin
  FParser.Process(Esc + '[38;5;300mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateDefault);
end;

procedure TTermParserTests.Process_SgrTrueColorOutOfRange_IsIgnored;
begin
  FParser.Process(Esc + '[38;2;256;0;0;1mA');

  Assert.IsTrue(CellStyle(0, 0).Foreground = TTermColor.CreateDefault);
  Assert.IsTrue(TTermAttribute.Bold in CellStyle(0, 0).Attributes);
end;

procedure TTermParserTests.Process_MaxAnswersInOneCall_AnswersEachQuery;
begin
  const Queries = DeviceAttributeQueries(TTermParser.MaxAnswersPerProcess);

  const Answers = CountAnswers(Queries);

  Assert.AreEqual(TTermParser.MaxAnswersPerProcess, Answers);
end;

procedure TTermParserTests.Process_MoreQueriesThanMaxAnswers_IgnoresTheRest;
begin
  const Queries = DeviceAttributeQueries(TTermParser.MaxAnswersPerProcess + 1000);

  const Answers = CountAnswers(Queries);

  Assert.AreEqual(TTermParser.MaxAnswersPerProcess, Answers);
end;

procedure TTermParserTests.Process_NextCallAfterMaxAnswers_AnswersAgain;
begin
  const Queries = DeviceAttributeQueries(TTermParser.MaxAnswersPerProcess + 1);
  CountAnswers(Queries);

  const Answers = CountAnswers(Esc + '[6n');

  Assert.AreEqual(1, Answers);
end;

procedure TTermParserTests.SetColorScheme_AfterMaxAnswers_StillSendsTheReport;
begin
  const Queries = DeviceAttributeQueries(TTermParser.MaxAnswersPerProcess + 1);
  FParser.Process(Esc + '[?2031h');
  FParser.Process(Queries);
  var Report := '';
  FParser.OnRespond := procedure(Reply: string)
    begin
      Report := Reply;
    end;

  FParser.SetColorScheme(False);

  Assert.AreEqual(Esc + '[?997;2n', Report);
end;

end.
