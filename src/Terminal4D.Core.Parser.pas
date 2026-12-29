unit Terminal4D.Core.Parser;

{$SCOPEDENUMS ON}

interface

uses
  System.SysUtils,
  Terminal4D.Core.Defines,
  Terminal4D.Core.ScreenBuffer,
  Terminal4D.Core.Emulator;

type
  TTermParserState = (Ground, Escape, Csi, Osc, Charset);

  // Answers OSC 10/11 default-color queries; return False when the index is
  // not supported so no response is sent.
  TTermColorQuery = reference to function(const ColorIndex: Integer; out Color: Cardinal): Boolean;

  TTermParser = class
  private const
    Esc = #27;
    Bell = #7;
    Backspace = #8;
    Tab = #9;
    LineFeedChar = #10;
    VerticalTab = #11;
    FormFeed = #12;
    CarriageReturnChar = #13;
    TabWidth = 8;
    MaxOscLength = 4096;
    MaxCsiLength = 256;
    MaxCsiParamValue = 65535;
    MaxColorComponent = 255;

  private
    FEmulator: TTermEmulator;
    FState: TTermParserState;
    FCsiParams: string;
    FCsiIsPrivate: Boolean;
    FCsiOverflow: Boolean;
    FOscPendingTerminator: Boolean;
    FOscBuffer: string;
    FBracketedPaste: Boolean;
    FMouseReport: Boolean;
    FMouseDrag: Boolean;
    FMouseSgr: Boolean;
    FColorSchemeNotify: Boolean;
    FSchemeIsDark: Boolean;
    FAnswersLeft: Integer;
    FOnRespond: TProc<string>;
    FOnColorQuery: TTermColorQuery;

    function ActiveBuffer: TTermScreenBuffer;
    procedure ProcessChar(const Ch: Char);
    procedure ProcessGround(const Ch: Char);
    procedure ProcessEscape(const Ch: Char);
    procedure ProcessCsi(const Ch: Char);
    procedure ProcessOsc(const Ch: Char);
    procedure ProcessCharset(const Ch: Char);
    procedure EnterCsi;
    procedure AppendCsiParam(const Ch: Char);

    procedure MoveToNextTabStop;
    procedure MoveCursorLeft;
    procedure MoveCursorRelative(const RowDelta: Integer; const ColDelta: Integer);
    procedure MoveCursorAbsolute(const Params: TArray<Integer>);
    procedure MoveToColumn(const Params: TArray<Integer>);
    procedure MoveToRow(const Params: TArray<Integer>);
    procedure CursorNextLine(const Count: Integer);
    procedure CursorPreviousLine(const Count: Integer);
    procedure NextLine;

    procedure DispatchEscape(const Ch: Char);
    procedure DispatchCsi(const FinalByte: Char);
    procedure DispatchOsc(const Terminator: string);
    procedure DispatchPrivateMode(const Params: TArray<Integer>; const Enable: Boolean);
    procedure SetScrollRegion(const Params: TArray<Integer>);
    procedure EraseDisplay(const Mode: Integer);
    procedure EraseLine(const Mode: Integer);
    procedure ApplySgr(const Params: TArray<Integer>);
    function ApplyExtendedColor(const Params: TArray<Integer>;
                                const StartIndex: Integer;
                                var Style: TTermCellStyle;
                                const IsForeground: Boolean): Integer;
    procedure ReportDeviceStatus(const Params: TArray<Integer>);
    procedure ReportPrivateDeviceStatus(const Params: TArray<Integer>);
    procedure ReportDeviceAttributes;
    function ColorSchemeReport: string;
    procedure Answer(const Reply: string);
    procedure Respond(const Data: string);

    function ParseCsiParams: TArray<Integer>;
    function ParseCsiParam(const Part: string): Integer;
    function IsDigitsOnly(const Text: string): Boolean;
    function ParamOr(const Params: TArray<Integer>; const Index: Integer; const Default: Integer): Integer;

  public const
    MaxAnswersPerProcess = 32;

  public
    constructor Create(const Emulator: TTermEmulator);

    // Answers at most MaxAnswersPerProcess queries in Data and ignores the
    // rest, so the answers stay small next to the output that asks for them.
    procedure Process(const Data: string);

    // Updates the color scheme reported to the child application; sends an
    // unsolicited DSR 997 report when the app enabled mode 2031.
    procedure SetColorScheme(const IsDark: Boolean);

    property BracketedPaste: Boolean read FBracketedPaste;
    property MouseReport: Boolean read FMouseReport;
    property MouseDrag: Boolean read FMouseDrag;
    property MouseSgr: Boolean read FMouseSgr;
    property ColorSchemeIsDark: Boolean read FSchemeIsDark;
    property OnRespond: TProc<string> read FOnRespond write FOnRespond;
    property OnColorQuery: TTermColorQuery read FOnColorQuery write FOnColorQuery;
  end;

implementation

uses
  System.Math;

constructor TTermParser.Create(const Emulator: TTermEmulator);
begin
  inherited Create;
  FEmulator := Emulator;
  FState := TTermParserState.Ground;
  FSchemeIsDark := True;
end;

function TTermParser.ActiveBuffer: TTermScreenBuffer;
begin
  Result := FEmulator.ActiveBuffer;
end;

procedure TTermParser.Process(const Data: string);
begin
  FAnswersLeft := MaxAnswersPerProcess;
  for var Ch in Data do
  begin
    ProcessChar(Ch);
  end;
end;

procedure TTermParser.ProcessChar(const Ch: Char);
begin
  case FState of
    TTermParserState.Ground: ProcessGround(Ch);
    TTermParserState.Escape: ProcessEscape(Ch);
    TTermParserState.Csi: ProcessCsi(Ch);
    TTermParserState.Osc: ProcessOsc(Ch);
    TTermParserState.Charset: ProcessCharset(Ch);
  end;
end;

procedure TTermParser.ProcessGround(const Ch: Char);
begin
  case Ch of
    Esc: FState := TTermParserState.Escape;
    CarriageReturnChar: ActiveBuffer.CarriageReturn;
    LineFeedChar, VerticalTab, FormFeed: ActiveBuffer.LineFeed;
    Backspace: MoveCursorLeft;
    Tab: MoveToNextTabStop;
    Bell: ;
  else
    var IsPrintable := (Ch >= ' ');
    if IsPrintable then
      ActiveBuffer.PutText(Ch, FEmulator.CurrentStyle);
  end;
end;

procedure TTermParser.ProcessEscape(const Ch: Char);
begin
  case Ch of
    '[': EnterCsi;
    ']':
    begin
      FOscBuffer := '';
      FState := TTermParserState.Osc;
    end;
    '(', ')', '*', '+': FState := TTermParserState.Charset;
  else
    DispatchEscape(Ch);
    FState := TTermParserState.Ground;
  end;
end;

procedure TTermParser.DispatchEscape(const Ch: Char);
begin
  case Ch of
    '7': FEmulator.SaveCursor;
    '8': FEmulator.RestoreCursor;
    'D': ActiveBuffer.LineFeed;
    'M': ActiveBuffer.ReverseLineFeed;
    'E': NextLine;
    'c': FEmulator.Reset;
  end;
end;

procedure TTermParser.EnterCsi;
begin
  FCsiParams := '';
  FCsiIsPrivate := False;
  FCsiOverflow := False;
  FState := TTermParserState.Csi;
end;

procedure TTermParser.AppendCsiParam(const Ch: Char);
begin
  const HasRoom = (FCsiParams.Length < MaxCsiLength);
  if HasRoom then
    FCsiParams := FCsiParams + Ch
  else
    FCsiOverflow := True;
end;

procedure TTermParser.ProcessCsi(const Ch: Char);
begin
  var IsParameterChar := (CharInSet(Ch, ['0'..'9', ';']));
  var IsPrivateMarker := (CharInSet(Ch, ['?', '<', '=', '>']));
  var IsIntermediate := ((Ch >= ' ') and (Ch <= '/'));
  var IsFinalByte := ((Ch >= '@') and (Ch <= '~'));

  if IsParameterChar then
    AppendCsiParam(Ch)
  else if IsPrivateMarker then
    FCsiIsPrivate := True
  else if IsFinalByte then
  begin
    if not FCsiOverflow then
      DispatchCsi(Ch);
    FState := TTermParserState.Ground;
  end
  else if not IsIntermediate then
    FState := TTermParserState.Ground;
end;

procedure TTermParser.ProcessOsc(const Ch: Char);
begin
  if FOscPendingTerminator then
  begin
    FOscPendingTerminator := False;
    FState := TTermParserState.Ground;
    if Ch = '\' then
      DispatchOsc(Esc + '\');
    Exit;
  end;

  if Ch = Bell then
  begin
    FState := TTermParserState.Ground;
    DispatchOsc(Bell);
  end
  else if Ch = Esc then
    FOscPendingTerminator := True
  else if FOscBuffer.Length < MaxOscLength then
    FOscBuffer := FOscBuffer + Ch;
end;

procedure TTermParser.DispatchOsc(const Terminator: string);
begin
  var SeparatorPos := FOscBuffer.IndexOf(';');
  if SeparatorPos < 0 then
    Exit;

  var Command := StrToIntDef(FOscBuffer.Substring(0, SeparatorPos), -1);
  var Payload := FOscBuffer.Substring(SeparatorPos + 1);

  // OSC 10/11 with a "?" payload queries the default foreground/background
  // color; TUI apps use this to pick a light or dark theme.
  var IsColorQuery := ((Command = 10) or (Command = 11)) and (Payload = '?');
  if not (IsColorQuery and Assigned(FOnColorQuery)) then
    Exit;

  var Color: Cardinal;
  if not FOnColorQuery(Command, Color) then
    Exit;

  var R := Color and $FF;
  var G := (Color shr 8) and $FF;
  var B := (Color shr 16) and $FF;
  const Reply = Format('%s]%d;rgb:%.2x%.2x/%.2x%.2x/%.2x%.2x%s', [Esc, Command, R, R, G, G, B, B, Terminator]);
  Answer(Reply);
end;

procedure TTermParser.ProcessCharset(const Ch: Char);
begin
  FState := TTermParserState.Ground;
end;

procedure TTermParser.DispatchCsi(const FinalByte: Char);
begin
  var Params := ParseCsiParams;

  if FCsiIsPrivate then
  begin
    case FinalByte of
      'h': DispatchPrivateMode(Params, True);
      'l': DispatchPrivateMode(Params, False);
      'n': ReportPrivateDeviceStatus(Params);
    end;
    Exit;
  end;

  var Primary := ParamOr(Params, 0, 1);
  var ErasePrimary := ParamOr(Params, 0, 0);

  case FinalByte of
    'A': MoveCursorRelative(-Primary, 0);
    'B': MoveCursorRelative(Primary, 0);
    'C': MoveCursorRelative(0, Primary);
    'D': MoveCursorRelative(0, -Primary);
    'E': CursorNextLine(Primary);
    'F': CursorPreviousLine(Primary);
    'G', '`': MoveToColumn(Params);
    'd': MoveToRow(Params);
    'H', 'f': MoveCursorAbsolute(Params);
    'J': EraseDisplay(ErasePrimary);
    'K': EraseLine(ErasePrimary);
    'L': ActiveBuffer.InsertLines(Primary);
    'M': ActiveBuffer.DeleteLines(Primary);
    '@': ActiveBuffer.InsertChars(Primary, FEmulator.CurrentStyle);
    'P': ActiveBuffer.DeleteChars(Primary, FEmulator.CurrentStyle);
    'X': ActiveBuffer.EraseChars(Primary, FEmulator.CurrentStyle);
    'S': ActiveBuffer.ScrollUp(Primary);
    'T': ActiveBuffer.ScrollDown(Primary);
    'r': SetScrollRegion(Params);
    'm': ApplySgr(Params);
    's': FEmulator.SaveCursor;
    'u': FEmulator.RestoreCursor;
    'n': ReportDeviceStatus(Params);
    'c': ReportDeviceAttributes;
  end;
end;

procedure TTermParser.DispatchPrivateMode(const Params: TArray<Integer>; const Enable: Boolean);
begin
  for var Mode in Params do
  begin
    case Mode of
      7: ActiveBuffer.AutoWrap := Enable;
      25: FEmulator.CursorVisible := Enable;
      47, 1047: FEmulator.SetAlternateScreenSimple(Enable);
      1048:
        if Enable then
          FEmulator.SaveCursor
        else
          FEmulator.RestoreCursor;
      1049: FEmulator.SetAlternateScreen(Enable);
      2004: FBracketedPaste := Enable;
      1000: FMouseReport := Enable;
      1002, 1003:
        begin
          FMouseReport := Enable;
          FMouseDrag := Enable;
        end;
      1006: FMouseSgr := Enable;
      2031: FColorSchemeNotify := Enable;
    end;
  end;
end;

procedure TTermParser.SetScrollRegion(const Params: TArray<Integer>);
begin
  var HasBounds := (Length(Params) >= 2);
  if HasBounds then
  begin
    var Top := Max(Params[0], 1) - 1;
    var Bottom := Max(Params[1], 1) - 1;
    ActiveBuffer.SetScrollRegion(Top, Bottom);
  end
  else
    ActiveBuffer.ResetScrollRegion;
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(0, 0));
end;

procedure TTermParser.MoveToNextTabStop;
begin
  var NextTabStop := (((ActiveBuffer.Cursor.Col div TabWidth) + 1) * TabWidth);
  var TargetCol := Min(NextTabStop, ActiveBuffer.Size.Cols - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(ActiveBuffer.Cursor.Row, TargetCol));
end;

procedure TTermParser.MoveCursorLeft;
begin
  var TargetCol := Max(ActiveBuffer.Cursor.Col - 1, 0);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(ActiveBuffer.Cursor.Row, TargetCol));
end;

procedure TTermParser.MoveCursorRelative(const RowDelta: Integer; const ColDelta: Integer);
begin
  var TargetRow := EnsureRange(ActiveBuffer.Cursor.Row + RowDelta, 0, ActiveBuffer.Size.Rows - 1);
  var TargetCol := EnsureRange(ActiveBuffer.Cursor.Col + ColDelta, 0, ActiveBuffer.Size.Cols - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(TargetRow, TargetCol));
end;

procedure TTermParser.MoveCursorAbsolute(const Params: TArray<Integer>);
begin
  var RequestedRow := ParamOr(Params, 0, 1);
  var RequestedCol := ParamOr(Params, 1, 1);
  var TargetRow := EnsureRange(RequestedRow - 1, 0, ActiveBuffer.Size.Rows - 1);
  var TargetCol := EnsureRange(RequestedCol - 1, 0, ActiveBuffer.Size.Cols - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(TargetRow, TargetCol));
end;

procedure TTermParser.MoveToColumn(const Params: TArray<Integer>);
begin
  var RequestedCol := ParamOr(Params, 0, 1);
  var TargetCol := EnsureRange(RequestedCol - 1, 0, ActiveBuffer.Size.Cols - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(ActiveBuffer.Cursor.Row, TargetCol));
end;

procedure TTermParser.MoveToRow(const Params: TArray<Integer>);
begin
  var RequestedRow := ParamOr(Params, 0, 1);
  var TargetRow := EnsureRange(RequestedRow - 1, 0, ActiveBuffer.Size.Rows - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(TargetRow, ActiveBuffer.Cursor.Col));
end;

procedure TTermParser.CursorNextLine(const Count: Integer);
begin
  var TargetRow := EnsureRange(ActiveBuffer.Cursor.Row + Count, 0, ActiveBuffer.Size.Rows - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(TargetRow, 0));
end;

procedure TTermParser.CursorPreviousLine(const Count: Integer);
begin
  var TargetRow := EnsureRange(ActiveBuffer.Cursor.Row - Count, 0, ActiveBuffer.Size.Rows - 1);
  ActiveBuffer.MoveCursorTo(TTermPosition.Create(TargetRow, 0));
end;

procedure TTermParser.NextLine;
begin
  ActiveBuffer.CarriageReturn;
  ActiveBuffer.LineFeed;
end;

procedure TTermParser.EraseDisplay(const Mode: Integer);
begin
  var Buffer := ActiveBuffer;
  var LastCol := (Buffer.Size.Cols - 1);
  var Style := FEmulator.CurrentStyle;
  case Mode of
    0:
    begin
      Buffer.ClearLine(Buffer.Cursor.Row, Buffer.Cursor.Col, LastCol, Style);
      for var Row := Buffer.Cursor.Row + 1 to Buffer.Size.Rows - 1 do
      begin
        Buffer.ClearLine(Row, 0, LastCol, Style);
      end;
    end;
    1:
    begin
      for var Row := 0 to Buffer.Cursor.Row - 1 do
      begin
        Buffer.ClearLine(Row, 0, LastCol, Style);
      end;
      Buffer.ClearLine(Buffer.Cursor.Row, 0, Buffer.Cursor.Col, Style);
    end;
    2, 3: Buffer.Clear(Style);
  end;
end;

procedure TTermParser.EraseLine(const Mode: Integer);
begin
  var Buffer := ActiveBuffer;
  var LastCol := (Buffer.Size.Cols - 1);
  var Style := FEmulator.CurrentStyle;
  case Mode of
    0: Buffer.ClearLine(Buffer.Cursor.Row, Buffer.Cursor.Col, LastCol, Style);
    1: Buffer.ClearLine(Buffer.Cursor.Row, 0, Buffer.Cursor.Col, Style);
    2: Buffer.ClearLine(Buffer.Cursor.Row, 0, LastCol, Style);
  end;
end;

procedure TTermParser.ApplySgr(const Params: TArray<Integer>);
begin
  var Style := FEmulator.CurrentStyle;
  var ParamCount := Length(Params);
  var HasNoParams := (ParamCount = 0);
  if HasNoParams then
  begin
    FEmulator.CurrentStyle := TTermCellStyle.CreateDefault;
    Exit;
  end;

  var Index := 0;
  while Index < ParamCount do
  begin
    case Params[Index] of
      0: Style := TTermCellStyle.CreateDefault;
      1: Include(Style.Attributes, TTermAttribute.Bold);
      2: Include(Style.Attributes, TTermAttribute.Faint);
      3: Include(Style.Attributes, TTermAttribute.Italic);
      4: Include(Style.Attributes, TTermAttribute.Underline);
      5: Include(Style.Attributes, TTermAttribute.Blink);
      7: Include(Style.Attributes, TTermAttribute.Inverse);
      8: Include(Style.Attributes, TTermAttribute.Hidden);
      9: Include(Style.Attributes, TTermAttribute.StrikeThrough);
      22: Style.Attributes := Style.Attributes - [TTermAttribute.Bold, TTermAttribute.Faint];
      23: Exclude(Style.Attributes, TTermAttribute.Italic);
      24: Exclude(Style.Attributes, TTermAttribute.Underline);
      25: Exclude(Style.Attributes, TTermAttribute.Blink);
      27: Exclude(Style.Attributes, TTermAttribute.Inverse);
      28: Exclude(Style.Attributes, TTermAttribute.Hidden);
      29: Exclude(Style.Attributes, TTermAttribute.StrikeThrough);
      30..37: Style.Foreground := TTermColor.CreateIndexed(Byte(Params[Index] - 30));
      38: Index := ApplyExtendedColor(Params, Index, Style, True);
      39: Style.Foreground := TTermColor.CreateDefault;
      40..47: Style.Background := TTermColor.CreateIndexed(Byte(Params[Index] - 40));
      48: Index := ApplyExtendedColor(Params, Index, Style, False);
      49: Style.Background := TTermColor.CreateDefault;
      90..97: Style.Foreground := TTermColor.CreateIndexed(Byte(Params[Index] - 90 + 8));
      100..107: Style.Background := TTermColor.CreateIndexed(Byte(Params[Index] - 100 + 8));
    end;
    Inc(Index);
  end;
  FEmulator.CurrentStyle := Style;
end;

function TTermParser.ApplyExtendedColor(const Params: TArray<Integer>;
                                        const StartIndex: Integer;
                                        var Style: TTermCellStyle;
                                        const IsForeground: Boolean): Integer;
begin
  Result := StartIndex;
  var ParamCount := Length(Params);
  var HasMode := ((StartIndex + 1) < ParamCount);
  if not HasMode then
    Exit;

  var Mode := Params[StartIndex + 1];
  var Color := TTermColor.CreateDefault;

  var IsIndexed := ((Mode = 5) and ((StartIndex + 2) < ParamCount));
  var IsRGB := ((Mode = 2) and ((StartIndex + 4) < ParamCount));

  if IsIndexed then
  begin
    Result := StartIndex + 2;
    const ColorIndex = Params[StartIndex + 2];
    const IsValidIndex = (ColorIndex <= MaxColorComponent);
    if not IsValidIndex then
      Exit;

    Color := TTermColor.CreateIndexed(Byte(ColorIndex));
  end
  else if IsRGB then
  begin
    Result := StartIndex + 4;
    const Red = Params[StartIndex + 2];
    const Green = Params[StartIndex + 3];
    const Blue = Params[StartIndex + 4];
    const IsValidRGB = ((Red <= MaxColorComponent) and (Green <= MaxColorComponent) and (Blue <= MaxColorComponent));
    if not IsValidRGB then
      Exit;

    Color := TTermColor.CreateRGB(Byte(Red), Byte(Green), Byte(Blue));
  end
  else
  begin
    Exit;
  end;

  if IsForeground then
    Style.Foreground := Color
  else
    Style.Background := Color;
end;

procedure TTermParser.ReportDeviceStatus(const Params: TArray<Integer>);
begin
  var Request := ParamOr(Params, 0, 0);
  case Request of
    5: Answer(Esc + '[0n');
    6:
    begin
      var Buffer := ActiveBuffer;
      const CursorPosition = Format('%s[%d;%dR', [Esc, Buffer.Cursor.Row + 1, Buffer.Cursor.Col + 1]);
      Answer(CursorPosition);
    end;
  end;
end;

procedure TTermParser.ReportPrivateDeviceStatus(const Params: TArray<Integer>);
begin
  var Request := ParamOr(Params, 0, 0);
  const IsColorSchemeQuery = (Request = 996);
  if not IsColorSchemeQuery then
    Exit;

  const Report = ColorSchemeReport;
  Answer(Report);
end;

function TTermParser.ColorSchemeReport: string;
begin
  var SchemeCode := 2;
  if FSchemeIsDark then
    SchemeCode := 1;
  Result := Format('%s[?997;%dn', [Esc, SchemeCode]);
end;

procedure TTermParser.SetColorScheme(const IsDark: Boolean);
begin
  if FSchemeIsDark = IsDark then
    Exit;

  FSchemeIsDark := IsDark;
  if not FColorSchemeNotify then
    Exit;

  const Report = ColorSchemeReport;
  Respond(Report);
end;

procedure TTermParser.ReportDeviceAttributes;
begin
  Answer(Esc + '[?1;2c');
end;

procedure TTermParser.Answer(const Reply: string);
begin
  const MayAnswer = (FAnswersLeft > 0);
  if not MayAnswer then
    Exit;

  Dec(FAnswersLeft);
  Respond(Reply);
end;

procedure TTermParser.Respond(const Data: string);
begin
  if Assigned(FOnRespond) then
    FOnRespond(Data);
end;

function TTermParser.ParseCsiParams: TArray<Integer>;
begin
  if FCsiParams.IsEmpty then
    Exit(nil);

  var Parts := FCsiParams.Split([';']);
  SetLength(Result, Length(Parts));
  for var Index := 0 to Length(Parts) - 1 do
  begin
    Result[Index] := ParseCsiParam(Parts[Index]);
  end;
end;

function TTermParser.ParseCsiParam(const Part: string): Integer;
begin
  var Value: Int64 := 0;
  const FitsInt64 = (TryStrToInt64(Part, Value));
  if FitsInt64 then
  begin
    const ClampedValue = Min(Value, MaxCsiParamValue);
    Exit(Integer(ClampedValue));
  end;

  const ExceedsInt64 = (IsDigitsOnly(Part));
  if ExceedsInt64 then
    Result := MaxCsiParamValue
  else
    Result := 0;
end;

function TTermParser.IsDigitsOnly(const Text: string): Boolean;
begin
  if Text.IsEmpty then
    Exit(False);

  for var Ch in Text do
  begin
    const IsDigit = (CharInSet(Ch, ['0'..'9']));
    if not IsDigit then
      Exit(False);
  end;
  Result := True;
end;

function TTermParser.ParamOr(const Params: TArray<Integer>; const Index: Integer; const Default: Integer): Integer;
begin
  var HasParam := ((Index < Length(Params)) and (Params[Index] > 0));
  if HasParam then
    Result := Params[Index]
  else
    Result := Default;
end;

end.
