unit Terminal4D.Core.ScreenBuffer;

{$SCOPEDENUMS ON}

interface

uses
  Terminal4D.Core.Defines;

type
  TTermScreenBuffer = class
  private type
    TTermRow = record
      Cells: TArray<TTermCell>;
      // True only while every cell equals TTermCell.CreateEmpty. Such a row is
      // reused and erased as it is; every write to a cell goes through
      // WritableCells, which sets it to False.
      IsEmpty: Boolean;
    end;

  private
    FSize: TTermSize;
    FRows: TArray<TTermRow>;
    // A ring of MaxHistory slots: the oldest line is at FHistoryStart, and a
    // line pushed onto a full ring takes the slot of the oldest one.
    FHistory: TArray<TTermRow>;
    FHistoryStart: Integer;
    FHistoryCount: Integer;
    FHistoryEnabled: Boolean;
    // One slot per screen row. It holds the empty rows while a block of rows
    // moves, so that moving rows allocates nothing.
    FSpareRows: TArray<TTermRow>;
    FCursor: TTermPosition;
    FScrollTop: Integer;
    FScrollBottom: Integer;
    FAutoWrap: Boolean;
    FPendingWrap: Boolean;

    procedure PutGlyph(const Text: string; const Width: Integer; const Style: TTermCellStyle);
    procedure AppendToPreviousCell(const Text: string);
    function WritableCells(const Row: Integer): TArray<TTermCell>;
    function CursorIsInScrollRegion: Boolean;
    procedure RemoveRowsAt(const Top: Integer; const Bottom: Integer; const Count: Integer; const KeepInHistory: Boolean);
    procedure InsertRowsAt(const Top: Integer; const Bottom: Integer; const Count: Integer);
    procedure PlaceSpareRows(const FirstRow: Integer; const RowCount: Integer);
    function MoveToHistory(const Row: TTermRow): TTermRow;
    function RecycleRow(const Row: TTermRow): TTermRow;
    function CreateEmptyRow(const Cols: Integer): TTermRow;
    procedure BlankCells(const Row: Integer; const FromCol: Integer; const ToCol: Integer; const Style: TTermCellStyle);
    function IsDefaultStyle(const Style: TTermCellStyle): Boolean;
    procedure EmptyCells(const Cells: TArray<TTermCell>);
    procedure FillCells(const Cells: TArray<TTermCell>; const FromCol: Integer; const ToCol: Integer; const Cell: TTermCell);
    procedure GuardSize(const Size: TTermSize);
    procedure GuardPosition(const Position: TTermPosition);
    function ClampRow(const Row: Integer): Integer;
    function ClampCol(const Col: Integer): Integer;

  public const
    MaxHistory = 5000;
    MaxCellTextLength = 32;

  public
    constructor Create(const Size: TTermSize);

    procedure PutText(const Text: string; const Style: TTermCellStyle);
    procedure CarriageReturn;
    procedure LineFeed;
    procedure ReverseLineFeed;
    procedure MoveCursorTo(const Position: TTermPosition);
    procedure SetScrollRegion(const Top: Integer; const Bottom: Integer);
    procedure ResetScrollRegion;
    procedure ScrollUp(const Count: Integer);
    procedure ScrollDown(const Count: Integer);
    procedure InsertLines(const Count: Integer);
    procedure DeleteLines(const Count: Integer);
    procedure InsertChars(const Count: Integer; const Style: TTermCellStyle);
    procedure DeleteChars(const Count: Integer; const Style: TTermCellStyle);
    procedure EraseChars(const Count: Integer; const Style: TTermCellStyle);
    procedure Clear(const Style: TTermCellStyle);
    procedure ClearLine(const Row: Integer; const FromCol: Integer; const ToCol: Integer; const Style: TTermCellStyle);
    procedure Resize(const NewSize: TTermSize);
    function GetCell(const Position: TTermPosition): TTermCell;
    function VirtualCell(const VirtualRow: Integer; const Col: Integer): TTermCell;
    // The text on the cursor's row, from the first column up to the cursor.
    function TextBeforeCursor: string;
    function ScrollbackCount: Integer;

    property Size: TTermSize read FSize;
    property Cursor: TTermPosition read FCursor;
    property ScrollTop: Integer read FScrollTop;
    property ScrollBottom: Integer read FScrollBottom;
    property AutoWrap: Boolean read FAutoWrap write FAutoWrap;
    property PendingWrap: Boolean read FPendingWrap;
    property HistoryEnabled: Boolean read FHistoryEnabled write FHistoryEnabled;
  end;

implementation

uses
  System.SysUtils,
  System.Math,
  Terminal4D.Core.CharWidth;

constructor TTermScreenBuffer.Create(const Size: TTermSize);
begin
  inherited Create;
  GuardSize(Size);
  FSize := Size;
  FCursor := TTermPosition.Create(0, 0);
  FScrollTop := 0;
  FScrollBottom := Size.Rows - 1;
  FAutoWrap := True;
  FPendingWrap := False;
  FHistoryEnabled := True;
  SetLength(FRows, Size.Rows);
  SetLength(FSpareRows, Size.Rows);
  for var Row := 0 to Size.Rows - 1 do
  begin
    FRows[Row] := CreateEmptyRow(Size.Cols);
  end;
end;

procedure TTermScreenBuffer.PutText(const Text: string; const Style: TTermCellStyle);
begin
  var Index := 1;
  while Index <= Text.Length do
  begin
    var UnitsConsumed := 0;
    var Codepoint := TTermCharWidth.CodepointAt(Text, Index, UnitsConsumed);
    var Glyph := Text.Substring(Index - 1, UnitsConsumed);
    var Width := TTermCharWidth.Measure(Codepoint);
    if Width = 0 then
      AppendToPreviousCell(Glyph)
    else
      PutGlyph(Glyph, Width, Style);
    Inc(Index, UnitsConsumed);
  end;
end;

procedure TTermScreenBuffer.PutGlyph(const Text: string; const Width: Integer; const Style: TTermCellStyle);
begin
  var ShouldWrapFirst := (FAutoWrap and FPendingWrap);
  if ShouldWrapFirst then
  begin
    CarriageReturn;
    LineFeed;
  end;
  FPendingWrap := False;

  var IsWideAtLastColumn := ((Width = 2) and (FCursor.Col = FSize.Cols - 1));
  if IsWideAtLastColumn then
  begin
    if FAutoWrap then
    begin
      WritableCells(FCursor.Row)[FCursor.Col] := TTermCell.CreateBlank(Style);
      CarriageReturn;
      LineFeed;
    end
    else
      Exit;
  end;

  var LeadCell := TTermCell.CreateEmpty;
  LeadCell.Text := Text;
  LeadCell.Style := Style;
  LeadCell.Width := Byte(Width);
  const Cells = WritableCells(FCursor.Row);
  Cells[FCursor.Col] := LeadCell;

  var HasSpacer := ((Width = 2) and (FCursor.Col + 1 < FSize.Cols));
  if HasSpacer then
    Cells[FCursor.Col + 1] := TTermCell.CreateSpacer(Style);

  var NextCol := (FCursor.Col + Width);
  var ReachesEnd := (NextCol >= FSize.Cols);
  if ReachesEnd then
  begin
    FCursor.Col := FSize.Cols - 1;
    FPendingWrap := FAutoWrap;
  end
  else
    FCursor.Col := NextCol;
end;

procedure TTermScreenBuffer.AppendToPreviousCell(const Text: string);
begin
  var TargetCol := FCursor.Col;
  var CursorIsAtFreshColumn := (not FPendingWrap);
  if CursorIsAtFreshColumn then
    TargetCol := FCursor.Col - 1;
  var HasPreviousCell := (TargetCol >= 0);
  if not HasPreviousCell then
    Exit;

  const CombinedText = FRows[FCursor.Row].Cells[TargetCol].Text + Text;
  const FitsInCell = (CombinedText.Length <= MaxCellTextLength);
  if FitsInCell then
    WritableCells(FCursor.Row)[TargetCol].Text := CombinedText;
end;

// The cells of a screen row, for a caller that writes to them.
function TTermScreenBuffer.WritableCells(const Row: Integer): TArray<TTermCell>;
begin
  FRows[Row].IsEmpty := False;
  Result := FRows[Row].Cells;
end;

procedure TTermScreenBuffer.CarriageReturn;
begin
  FCursor.Col := 0;
  FPendingWrap := False;
end;

procedure TTermScreenBuffer.LineFeed;
begin
  FPendingWrap := False;
  var AtScrollBottom := (FCursor.Row = FScrollBottom);
  if AtScrollBottom then
    ScrollUp(1)
  else if FCursor.Row < FSize.Rows - 1 then
    FCursor.Row := FCursor.Row + 1;
end;

procedure TTermScreenBuffer.ReverseLineFeed;
begin
  FPendingWrap := False;
  var AtScrollTop := (FCursor.Row = FScrollTop);
  if AtScrollTop then
    ScrollDown(1)
  else if FCursor.Row > 0 then
    FCursor.Row := FCursor.Row - 1;
end;

procedure TTermScreenBuffer.MoveCursorTo(const Position: TTermPosition);
begin
  GuardPosition(Position);
  FCursor := Position;
  FPendingWrap := False;
end;

procedure TTermScreenBuffer.SetScrollRegion(const Top: Integer; const Bottom: Integer);
begin
  var NormalizedTop := ClampRow(Top);
  var NormalizedBottom := ClampRow(Bottom);
  var IsValidRegion := (NormalizedTop < NormalizedBottom);
  if IsValidRegion then
  begin
    FScrollTop := NormalizedTop;
    FScrollBottom := NormalizedBottom;
  end
  else
    ResetScrollRegion;
end;

procedure TTermScreenBuffer.ResetScrollRegion;
begin
  FScrollTop := 0;
  FScrollBottom := FSize.Rows - 1;
end;

procedure TTermScreenBuffer.ScrollUp(const Count: Integer);
begin
  const KeepsLines = (FHistoryEnabled and (FScrollTop = 0));
  RemoveRowsAt(FScrollTop, FScrollBottom, Count, KeepsLines);
end;

procedure TTermScreenBuffer.ScrollDown(const Count: Integer);
begin
  InsertRowsAt(FScrollTop, FScrollBottom, Count);
end;

procedure TTermScreenBuffer.InsertLines(const Count: Integer);
begin
  if not CursorIsInScrollRegion then
    Exit;

  InsertRowsAt(FCursor.Row, FScrollBottom, Count);
end;

procedure TTermScreenBuffer.DeleteLines(const Count: Integer);
begin
  if not CursorIsInScrollRegion then
    Exit;

  RemoveRowsAt(FCursor.Row, FScrollBottom, Count, False);
end;

function TTermScreenBuffer.CursorIsInScrollRegion: Boolean;
begin
  Result := ((FCursor.Row >= FScrollTop) and (FCursor.Row <= FScrollBottom));
end;

// Takes Count rows away at Top. The rows below them move up as far as Bottom,
// and empty rows fill the space that opens at Bottom. Every row moves once,
// whatever Count is.
procedure TTermScreenBuffer.RemoveRowsAt(const Top: Integer; const Bottom: Integer; const Count: Integer; const KeepInHistory: Boolean);
begin
  const RowsInBlock = (Bottom - Top + 1);
  const RowCount = Min(Count, RowsInBlock);
  const HasRowsToRemove = (RowCount > 0);
  if not HasRowsToRemove then
    Exit;

  for var Index := 0 to RowCount - 1 do
  begin
    if KeepInHistory then
      FSpareRows[Index] := MoveToHistory(FRows[Top + Index])
    else
      FSpareRows[Index] := RecycleRow(FRows[Top + Index]);
  end;

  for var Row := Top to Bottom - RowCount do
  begin
    FRows[Row] := FRows[Row + RowCount];
  end;

  PlaceSpareRows(Bottom - RowCount + 1, RowCount);
end;

// Puts Count empty rows at Top. The rows from Top on move down as far as
// Bottom, and the rows that would pass Bottom are the ones that get reused.
procedure TTermScreenBuffer.InsertRowsAt(const Top: Integer; const Bottom: Integer; const Count: Integer);
begin
  const RowsInBlock = (Bottom - Top + 1);
  const RowCount = Min(Count, RowsInBlock);
  const HasRowsToInsert = (RowCount > 0);
  if not HasRowsToInsert then
    Exit;

  const FirstRowToReuse = (Bottom - RowCount + 1);
  for var Index := 0 to RowCount - 1 do
  begin
    FSpareRows[Index] := RecycleRow(FRows[FirstRowToReuse + Index]);
  end;

  for var Row := Bottom downto Top + RowCount do
  begin
    FRows[Row] := FRows[Row - RowCount];
  end;

  PlaceSpareRows(Top, RowCount);
end;

procedure TTermScreenBuffer.PlaceSpareRows(const FirstRow: Integer; const RowCount: Integer);
begin
  for var Index := 0 to RowCount - 1 do
  begin
    FRows[FirstRow + Index] := FSpareRows[Index];
    FSpareRows[Index] := Default(TTermRow);
  end;
end;

// Adds Row to the scrollback as its newest line and returns an empty row to
// take its place on the screen: the line that drops out of a full scrollback,
// or a new row while the scrollback still grows.
function TTermScreenBuffer.MoveToHistory(const Row: TTermRow): TTermRow;
begin
  const IsFirstLine = (FHistory = nil);
  if IsFirstLine then
    SetLength(FHistory, MaxHistory);

  const Slot = (FHistoryStart + FHistoryCount) mod MaxHistory;
  const IsFull = (FHistoryCount = MaxHistory);
  if IsFull then
  begin
    Result := RecycleRow(FHistory[Slot]);
    FHistoryStart := (FHistoryStart + 1) mod MaxHistory;
  end
  else
  begin
    Result := CreateEmptyRow(FSize.Cols);
    Inc(FHistoryCount);
  end;

  FHistory[Slot] := Row;
end;

// Returns Row with every cell empty. A line of the scrollback keeps the width
// the screen had when it scrolled off; such a row is replaced by a new one of
// the current width.
function TTermScreenBuffer.RecycleRow(const Row: TTermRow): TTermRow;
begin
  const HasCurrentWidth = (Length(Row.Cells) = FSize.Cols);
  if not HasCurrentWidth then
  begin
    Result := CreateEmptyRow(FSize.Cols);
    Exit;
  end;

  Result := Row;
  if Result.IsEmpty then
    Exit;

  EmptyCells(Result.Cells);
  Result.IsEmpty := True;
end;

function TTermScreenBuffer.ScrollbackCount: Integer;
begin
  Result := FHistoryCount;
end;

function TTermScreenBuffer.VirtualCell(const VirtualRow: Integer; const Col: Integer): TTermCell;
begin
  const IsBeforeHistory = (VirtualRow < 0);
  if IsBeforeHistory then
    Exit(TTermCell.CreateEmpty);

  var SourceRow: TArray<TTermCell>;
  if VirtualRow < FHistoryCount then
    SourceRow := FHistory[(FHistoryStart + VirtualRow) mod MaxHistory].Cells
  else
  begin
    var ScreenRow := VirtualRow - FHistoryCount;
    var InScreen := (ScreenRow < FSize.Rows);
    if not InScreen then
      Exit(TTermCell.CreateEmpty);
    SourceRow := FRows[ScreenRow].Cells;
  end;

  var InRow := ((Col >= 0) and (Col < Length(SourceRow)));
  if InRow then
    Result := SourceRow[Col]
  else
    Result := TTermCell.CreateEmpty;
end;

procedure TTermScreenBuffer.InsertChars(const Count: Integer; const Style: TTermCellStyle);
begin
  const Cells = WritableCells(FCursor.Row);
  var MaxChars := (FSize.Cols - FCursor.Col);
  var CharsToInsert := Min(Count, MaxChars);
  for var Col := FSize.Cols - 1 downto FCursor.Col + CharsToInsert do
  begin
    Cells[Col] := Cells[Col - CharsToInsert];
  end;
  const BlankCell = TTermCell.CreateBlank(Style);
  FillCells(Cells, FCursor.Col, FCursor.Col + CharsToInsert - 1, BlankCell);
end;

procedure TTermScreenBuffer.DeleteChars(const Count: Integer; const Style: TTermCellStyle);
begin
  const Cells = WritableCells(FCursor.Row);
  var MaxChars := (FSize.Cols - FCursor.Col);
  var CharsToDelete := Min(Count, MaxChars);
  for var Col := FCursor.Col to FSize.Cols - 1 - CharsToDelete do
  begin
    Cells[Col] := Cells[Col + CharsToDelete];
  end;
  const BlankCell = TTermCell.CreateBlank(Style);
  FillCells(Cells, FSize.Cols - CharsToDelete, FSize.Cols - 1, BlankCell);
end;

procedure TTermScreenBuffer.EraseChars(const Count: Integer; const Style: TTermCellStyle);
begin
  var MaxChars := (FSize.Cols - FCursor.Col);
  var CharsToErase := Min(Count, MaxChars);
  BlankCells(FCursor.Row, FCursor.Col, FCursor.Col + CharsToErase - 1, Style);
end;

procedure TTermScreenBuffer.Clear(const Style: TTermCellStyle);
begin
  for var Row := 0 to FSize.Rows - 1 do
  begin
    BlankCells(Row, 0, FSize.Cols - 1, Style);
  end;
end;

procedure TTermScreenBuffer.ClearLine(const Row: Integer; const FromCol: Integer; const ToCol: Integer; const Style: TTermCellStyle);
begin
  GuardPosition(TTermPosition.Create(Row, FromCol));
  GuardPosition(TTermPosition.Create(Row, ToCol));
  BlankCells(Row, FromCol, ToCol, Style);
end;

// Makes the cells FromCol to ToCol of a screen row blank cells of Style. A
// blank cell of the default style is an empty cell, so an empty row stays as
// it is, and a row that gets such cells from end to end becomes an empty row.
procedure TTermScreenBuffer.BlankCells(const Row: Integer; const FromCol: Integer; const ToCol: Integer; const Style: TTermCellStyle);
begin
  const MakesEmptyCells = IsDefaultStyle(Style);
  const IsAlreadyBlank = (MakesEmptyCells and FRows[Row].IsEmpty);
  if IsAlreadyBlank then
    Exit;

  const Cells = WritableCells(Row);
  const BlankCell = TTermCell.CreateBlank(Style);
  FillCells(Cells, FromCol, ToCol, BlankCell);

  const CoversTheRow = ((FromCol = 0) and (ToCol = FSize.Cols - 1));
  FRows[Row].IsEmpty := (MakesEmptyCells and CoversTheRow);
end;

function TTermScreenBuffer.IsDefaultStyle(const Style: TTermCellStyle): Boolean;
begin
  const DefaultStyle = TTermCellStyle.CreateDefault;
  Result := ((Style.Foreground = DefaultStyle.Foreground) and
             (Style.Background = DefaultStyle.Background) and
             (Style.Attributes = DefaultStyle.Attributes));
end;

procedure TTermScreenBuffer.Resize(const NewSize: TTermSize);
begin
  GuardSize(NewSize);
  var NewRows: TArray<TTermRow>;
  SetLength(NewRows, NewSize.Rows);
  for var Row := 0 to NewSize.Rows - 1 do
  begin
    NewRows[Row] := CreateEmptyRow(NewSize.Cols);
    var CanCopyRow := (Row < FSize.Rows);
    if CanCopyRow then
    begin
      var ColsToCopy := Min(FSize.Cols, NewSize.Cols);
      for var Col := 0 to ColsToCopy - 1 do
      begin
        NewRows[Row].Cells[Col] := FRows[Row].Cells[Col];
      end;
      NewRows[Row].IsEmpty := FRows[Row].IsEmpty;
    end;
  end;
  FRows := NewRows;
  FSpareRows := nil;
  SetLength(FSpareRows, NewSize.Rows);
  FSize := NewSize;
  ResetScrollRegion;
  FPendingWrap := False;
  FCursor.Row := ClampRow(FCursor.Row);
  FCursor.Col := ClampCol(FCursor.Col);
end;

function TTermScreenBuffer.GetCell(const Position: TTermPosition): TTermCell;
begin
  GuardPosition(Position);
  Result := FRows[Position.Row].Cells[Position.Col];
end;

function TTermScreenBuffer.TextBeforeCursor: string;
begin
  Result := '';

  for var Col := 0 to FCursor.Col - 1 do
  begin
    const Cell = FRows[FCursor.Row].Cells[Col];
    if Cell.IsSpacer then
      Continue;

    if Cell.IsEmpty then
      Result := Result + ' '
    else
      Result := Result + Cell.Text;
  end;
end;

function TTermScreenBuffer.CreateEmptyRow(const Cols: Integer): TTermRow;
begin
  Result := Default(TTermRow);
  SetLength(Result.Cells, Cols);
  EmptyCells(Result.Cells);
  Result.IsEmpty := True;
end;

procedure TTermScreenBuffer.EmptyCells(const Cells: TArray<TTermCell>);
begin
  const EmptyCell = TTermCell.CreateEmpty;
  FillCells(Cells, 0, Length(Cells) - 1, EmptyCell);
end;

// Makes the cells FromCol to ToCol equal to Cell. It assigns the fields one
// by one: copying a whole cell costs several times as much, and a scroll or
// erase command can pass every row of the screen through here.
procedure TTermScreenBuffer.FillCells(const Cells: TArray<TTermCell>; const FromCol: Integer; const ToCol: Integer; const Cell: TTermCell);
begin
  for var Col := FromCol to ToCol do
  begin
    Cells[Col].Text  := Cell.Text;
    Cells[Col].Style := Cell.Style;
    Cells[Col].Width := Cell.Width;
  end;
end;

function TTermScreenBuffer.ClampRow(const Row: Integer): Integer;
begin
  Result := EnsureRange(Row, 0, FSize.Rows - 1);
end;

function TTermScreenBuffer.ClampCol(const Col: Integer): Integer;
begin
  Result := EnsureRange(Col, 0, FSize.Cols - 1);
end;

procedure TTermScreenBuffer.GuardSize(const Size: TTermSize);
begin
  var IsValid := ((Size.Rows > 0) and (Size.Cols > 0));
  if not IsValid then
    raise ETermInvalidSize.CreateFmt('Invalid terminal size %dx%d: rows and cols must be positive', [Size.Rows, Size.Cols]);
end;

procedure TTermScreenBuffer.GuardPosition(const Position: TTermPosition);
begin
  var IsInside := ((Position.Row >= 0) and (Position.Row < FSize.Rows) and (Position.Col >= 0) and (Position.Col < FSize.Cols));
  if not IsInside then
    raise ETermInvalidPosition.CreateFmt('Position (%d,%d) is outside buffer of %d rows and %d cols', [Position.Row, Position.Col, FSize.Rows, FSize.Cols]);
end;

end.
