unit Terminal4D.Core.ScreenBuffer;

{$SCOPEDENUMS ON}

interface

uses
  Terminal4D.Core.Defines;

type
  TTermScreenBuffer = class
  private
    FSize: TTermSize;
    FCells: TArray<TArray<TTermCell>>;
    // A ring of MaxHistory slots: the oldest line is at FHistoryStart, and a
    // line pushed onto a full ring takes the slot of the oldest one.
    FHistory: TArray<TArray<TTermCell>>;
    FHistoryStart: Integer;
    FHistoryCount: Integer;
    FHistoryEnabled: Boolean;
    FCursor: TTermPosition;
    FScrollTop: Integer;
    FScrollBottom: Integer;
    FAutoWrap: Boolean;
    FPendingWrap: Boolean;

    procedure PushHistory(const Row: TArray<TTermCell>);
    procedure PutGlyph(const Text: string; const Width: Integer; const Style: TTermCellStyle);
    procedure AppendToPreviousCell(const Text: string);
    procedure ScrollUpOnce;
    procedure ScrollDownOnce;
    function ScrollRegionHeight: Integer;
    function CreateEmptyRow(const Cols: Integer): TArray<TTermCell>;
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
  SetLength(FCells, Size.Rows);
  for var Row := 0 to Size.Rows - 1 do
  begin
    FCells[Row] := CreateEmptyRow(Size.Cols);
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
      FCells[FCursor.Row][FCursor.Col] := TTermCell.CreateBlank(Style);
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
  FCells[FCursor.Row][FCursor.Col] := LeadCell;

  var HasSpacer := ((Width = 2) and (FCursor.Col + 1 < FSize.Cols));
  if HasSpacer then
    FCells[FCursor.Row][FCursor.Col + 1] := TTermCell.CreateSpacer(Style);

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

  const CombinedText = FCells[FCursor.Row][TargetCol].Text + Text;
  const FitsInCell = (CombinedText.Length <= MaxCellTextLength);
  if FitsInCell then
    FCells[FCursor.Row][TargetCol].Text := CombinedText;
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
    ScrollUpOnce
  else if FCursor.Row < FSize.Rows - 1 then
    FCursor.Row := FCursor.Row + 1;
end;

procedure TTermScreenBuffer.ReverseLineFeed;
begin
  FPendingWrap := False;
  var AtScrollTop := (FCursor.Row = FScrollTop);
  if AtScrollTop then
    ScrollDownOnce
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
  const RegionHeight = ScrollRegionHeight;
  const LinesToScroll = Min(Count, RegionHeight);
  for var Step := 1 to LinesToScroll do
  begin
    ScrollUpOnce;
  end;
end;

procedure TTermScreenBuffer.ScrollDown(const Count: Integer);
begin
  const RegionHeight = ScrollRegionHeight;
  const LinesToScroll = Min(Count, RegionHeight);
  for var Step := 1 to LinesToScroll do
  begin
    ScrollDownOnce;
  end;
end;

function TTermScreenBuffer.ScrollRegionHeight: Integer;
begin
  Result := (FScrollBottom - FScrollTop + 1);
end;

procedure TTermScreenBuffer.ScrollUpOnce;
begin
  var CapturesHistory := (FHistoryEnabled and (FScrollTop = 0));
  if CapturesHistory then
    PushHistory(FCells[FScrollTop]);

  for var Row := FScrollTop to FScrollBottom - 1 do
  begin
    FCells[Row] := FCells[Row + 1];
  end;
  FCells[FScrollBottom] := CreateEmptyRow(FSize.Cols);
end;

procedure TTermScreenBuffer.PushHistory(const Row: TArray<TTermCell>);
begin
  const IsFirstLine = (FHistory = nil);
  if IsFirstLine then
    SetLength(FHistory, MaxHistory);

  const Slot = (FHistoryStart + FHistoryCount) mod MaxHistory;
  FHistory[Slot] := Row;

  const IsFull = (FHistoryCount = MaxHistory);
  if IsFull then
    FHistoryStart := (FHistoryStart + 1) mod MaxHistory
  else
    Inc(FHistoryCount);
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
    SourceRow := FHistory[(FHistoryStart + VirtualRow) mod MaxHistory]
  else
  begin
    var ScreenRow := VirtualRow - FHistoryCount;
    var InScreen := (ScreenRow < FSize.Rows);
    if not InScreen then
      Exit(TTermCell.CreateEmpty);
    SourceRow := FCells[ScreenRow];
  end;

  var InRow := ((Col >= 0) and (Col < Length(SourceRow)));
  if InRow then
    Result := SourceRow[Col]
  else
    Result := TTermCell.CreateEmpty;
end;

procedure TTermScreenBuffer.ScrollDownOnce;
begin
  for var Row := FScrollBottom downto FScrollTop + 1 do
  begin
    FCells[Row] := FCells[Row - 1];
  end;
  FCells[FScrollTop] := CreateEmptyRow(FSize.Cols);
end;

procedure TTermScreenBuffer.InsertLines(const Count: Integer);
begin
  var CursorInsideRegion := ((FCursor.Row >= FScrollTop) and (FCursor.Row <= FScrollBottom));
  if not CursorInsideRegion then
    Exit;

  var MaxLines := (FScrollBottom - FCursor.Row + 1);
  var LinesToInsert := Min(Count, MaxLines);
  for var Step := 1 to LinesToInsert do
  begin
    for var Row := FScrollBottom downto FCursor.Row + 1 do
    begin
      FCells[Row] := FCells[Row - 1];
    end;
    FCells[FCursor.Row] := CreateEmptyRow(FSize.Cols);
  end;
end;

procedure TTermScreenBuffer.DeleteLines(const Count: Integer);
begin
  var CursorInsideRegion := ((FCursor.Row >= FScrollTop) and (FCursor.Row <= FScrollBottom));
  if not CursorInsideRegion then
    Exit;

  var MaxLines := (FScrollBottom - FCursor.Row + 1);
  var LinesToDelete := Min(Count, MaxLines);
  for var Step := 1 to LinesToDelete do
  begin
    for var Row := FCursor.Row to FScrollBottom - 1 do
    begin
      FCells[Row] := FCells[Row + 1];
    end;
    FCells[FScrollBottom] := CreateEmptyRow(FSize.Cols);
  end;
end;

procedure TTermScreenBuffer.InsertChars(const Count: Integer; const Style: TTermCellStyle);
begin
  var Row := FCursor.Row;
  var MaxChars := (FSize.Cols - FCursor.Col);
  var CharsToInsert := Min(Count, MaxChars);
  for var Col := FSize.Cols - 1 downto FCursor.Col + CharsToInsert do
  begin
    FCells[Row][Col] := FCells[Row][Col - CharsToInsert];
  end;
  for var Col := FCursor.Col to FCursor.Col + CharsToInsert - 1 do
  begin
    FCells[Row][Col] := TTermCell.CreateBlank(Style);
  end;
end;

procedure TTermScreenBuffer.DeleteChars(const Count: Integer; const Style: TTermCellStyle);
begin
  var Row := FCursor.Row;
  var MaxChars := (FSize.Cols - FCursor.Col);
  var CharsToDelete := Min(Count, MaxChars);
  for var Col := FCursor.Col to FSize.Cols - 1 - CharsToDelete do
  begin
    FCells[Row][Col] := FCells[Row][Col + CharsToDelete];
  end;
  for var Col := FSize.Cols - CharsToDelete to FSize.Cols - 1 do
  begin
    FCells[Row][Col] := TTermCell.CreateBlank(Style);
  end;
end;

procedure TTermScreenBuffer.EraseChars(const Count: Integer; const Style: TTermCellStyle);
begin
  var Row := FCursor.Row;
  var MaxChars := (FSize.Cols - FCursor.Col);
  var CharsToErase := Min(Count, MaxChars);
  for var Col := FCursor.Col to FCursor.Col + CharsToErase - 1 do
  begin
    FCells[Row][Col] := TTermCell.CreateBlank(Style);
  end;
end;

procedure TTermScreenBuffer.Clear(const Style: TTermCellStyle);
begin
  for var Row := 0 to FSize.Rows - 1 do
  begin
    for var Col := 0 to FSize.Cols - 1 do
    begin
      FCells[Row][Col] := TTermCell.CreateBlank(Style);
    end;
  end;
end;

procedure TTermScreenBuffer.ClearLine(const Row: Integer; const FromCol: Integer; const ToCol: Integer; const Style: TTermCellStyle);
begin
  GuardPosition(TTermPosition.Create(Row, FromCol));
  GuardPosition(TTermPosition.Create(Row, ToCol));
  for var Col := FromCol to ToCol do
  begin
    FCells[Row][Col] := TTermCell.CreateBlank(Style);
  end;
end;

procedure TTermScreenBuffer.Resize(const NewSize: TTermSize);
begin
  GuardSize(NewSize);
  var NewCells: TArray<TArray<TTermCell>>;
  SetLength(NewCells, NewSize.Rows);
  for var Row := 0 to NewSize.Rows - 1 do
  begin
    NewCells[Row] := CreateEmptyRow(NewSize.Cols);
    var CanCopyRow := (Row < FSize.Rows);
    if CanCopyRow then
    begin
      var ColsToCopy := Min(FSize.Cols, NewSize.Cols);
      for var Col := 0 to ColsToCopy - 1 do
      begin
        NewCells[Row][Col] := FCells[Row][Col];
      end;
    end;
  end;
  FCells := NewCells;
  FSize := NewSize;
  ResetScrollRegion;
  FPendingWrap := False;
  FCursor.Row := ClampRow(FCursor.Row);
  FCursor.Col := ClampCol(FCursor.Col);
end;

function TTermScreenBuffer.GetCell(const Position: TTermPosition): TTermCell;
begin
  GuardPosition(Position);
  Result := FCells[Position.Row][Position.Col];
end;

function TTermScreenBuffer.TextBeforeCursor: string;
begin
  Result := '';

  for var Col := 0 to FCursor.Col - 1 do
  begin
    const Cell = FCells[FCursor.Row][Col];
    if Cell.IsSpacer then
      Continue;

    if Cell.IsEmpty then
      Result := Result + ' '
    else
      Result := Result + Cell.Text;
  end;
end;

function TTermScreenBuffer.CreateEmptyRow(const Cols: Integer): TArray<TTermCell>;
begin
  SetLength(Result, Cols);
  for var Col := 0 to Cols - 1 do
  begin
    Result[Col] := TTermCell.CreateEmpty;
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
