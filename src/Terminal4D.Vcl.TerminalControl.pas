unit Terminal4D.Vcl.TerminalControl;

{$SCOPEDENUMS ON}

interface

uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.Math,
  System.Hash,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Graphics,
  Terminal4D.Core.Defines,
  Terminal4D.Core.ScreenBuffer,
  Terminal4D.Core.Emulator,
  Terminal4D.Core.Parser,
  Terminal4D.Core.Utf8Decoder,
  Terminal4D.Core.SessionToken,
  Terminal4D.Core.OutputBacklog,
  Terminal4D.ConPty;

type
  TTerminal4DControl = class(TCustomControl)
  private
    FEmulator: TTermEmulator;
    FParser: TTermParser;
    FConPty: TTermConPty;
    FSession: ITermSessionToken;
    FBacklog: ITermOutputBacklog;
    FLastPaintPause: UInt64;
    FDecoder: TTermUtf8Decoder;
    FCharWidth: Integer;
    FCharHeight: Integer;
    FScrollOffset: Integer;
    FOnScrollbackChange: TNotifyEvent;
    FOnScrollbackPositionChange: TNotifyEvent;
    FSelectionActive: Boolean;
    FHasSelection: Boolean;
    FSelectionAnchor: TTermPosition;
    FSelectionEnd: TTermPosition;
    FOnTerminated: TNotifyEvent;
    FGlyphKnown: TDictionary<string, Boolean>;
    FGlyphProbe: TBitmap;
    FFrame: TBitmap;
    FRowMarks: TArray<Integer>;
    FEnvironment: TStrings;

    function PrimaryFontHasGlyphs(const Text: string): Boolean;
    procedure UpdateMetrics;
    function VisibleCols: Integer;
    function VisibleRows: Integer;
    procedure SyncSize;
    procedure AttachSessionEvents(const Session: ITermSessionToken; const Backlog: ITermOutputBacklog);
    procedure HandleIncoming(const Data: TBytes);
    procedure LetWaitingMessagesThrough;
    procedure HandleExit;
    procedure SnapToBottom;
    procedure SetScrollOffset(const Value: Integer);
    procedure NotifyScrollbackChange;
    procedure NotifyScrollbackPositionChange;
    function GetScrollbackCount: Integer;
    function GetVisibleRowCount: Integer;
    function TopVirtualRow: Integer;
    function PositionFromPoint(const X: Integer; const Y: Integer): TTermPosition;
    procedure NormalizeSelection(out StartPos: TTermPosition; out EndPos: TTermPosition);
    function IsCellSelected(const VirtualRow: Integer; const Col: Integer): Boolean;
    procedure CopySelection;
    procedure PasteClipboard;
    function HandleClipboardShortcut(const Key: Word; const Shift: TShiftState): Boolean;
    function AppWantsMouse(const Shift: TShiftState): Boolean;
    function MouseButtonCode(const Button: TMouseButton): Integer;
    function ButtonCodeFromShift(const Shift: TShiftState): Integer;
    procedure ReportMouse(const ButtonCode: Integer; const X: Integer; const Y: Integer; const Pressed: Boolean; const Motion: Boolean);
    procedure AdjustFontSize(const Delta: Integer);
    function GetFontSize: Integer;
    procedure SetFontSize(const Value: Integer);
    procedure SetEnvironment(const Value: TStrings);
    procedure PrepareFrame;
    procedure ForgetFrame;
    function RowArea(const Row: Integer): TRect;
    function RowMark(const Row: Integer): Integer;
    function ShownCursorRow: Integer;
    procedure InvalidateChangedRows;
    procedure PaintBackground;
    function DefaultForegroundColor: TColor;
    function DefaultBackgroundColor: TColor;
    procedure PaintRow(const Row: Integer);
    procedure PaintCursor;
    procedure ApplyFontStyle(const Cell: TTermCell);
    procedure WMGetDlgCode(var Message: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;

  protected
    procedure PaintWindow(DC: HDC); override;
    procedure Paint; override;
    procedure Resize; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X: Integer; Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X: Integer; Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X: Integer; Y: Integer); override;

  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    procedure Start(const Command: string; const WorkingDir: string = '');
    procedure Stop;
    function Running: Boolean;
    procedure SendToChild(const Text: string);

    // The text on the cursor's row, from the first column up to the cursor, so
    // the host can tell where the child awaits input.
    function TextBeforeCursor: string;

    // Re-applies TTermPalette.Scheme: repaints with the new colors and reports
    // the scheme change to the child application (DSR 997 when enabled).
    procedure RefreshPalette;

    property FontSize: Integer read GetFontSize write SetFontSize;
    { Scroll position and history length for synchronizing a host scrollbar. }
    property ScrollbackCount: Integer read GetScrollbackCount;
    /// <summary>Number of terminal rows currently visible.</summary>
    property VisibleRowCount: Integer read GetVisibleRowCount;
    /// <summary>Rows above the bottom of the scrollback view.</summary>
    property ScrollOffset: Integer read FScrollOffset write SetScrollOffset;
    /// <summary>Raised when the number of scrollback rows changes.</summary>
    property OnScrollbackChange: TNotifyEvent read FOnScrollbackChange write FOnScrollbackChange;
    /// <summary>Raised when the displayed scroll position changes.</summary>
    property OnScrollbackPositionChange: TNotifyEvent read FOnScrollbackPositionChange write FOnScrollbackPositionChange;
    // NAME=VALUE pairs applied on top of the environment of this process when
    // Start launches the child. An empty value removes the variable for the
    // child. A change takes effect at the next Start.
    property Environment: TStrings read FEnvironment write SetEnvironment;
    property OnTerminated: TNotifyEvent read FOnTerminated write FOnTerminated;
  end;

implementation

uses
  Vcl.Clipbrd,
  Terminal4D.Vcl.Palette,
  Terminal4D.Vcl.KeyMap;

const
  InitialCols = 80;
  InitialRows = 25;
  WheelLines = 3;
  NoRow = -1;
  UnpaintedMark = 0;
  MarkSeed = 1;
  DefaultFontSize = 12;
  DesignPixelsPerInch = 96;
  PointsPerInch = 72;
  MinFontSize = 6;
  MaxFontSize = 48;
  FallbackFontName = 'Segoe UI Symbol';
  MaxGlyphCacheEntries = 4096;
  MaxPendingOutputChunks = 16;
  MessageLoopPauseMs = 10;
  PaintPauseIntervalMs = 50;

constructor TTerminal4DControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque, csCaptureMouse, csDoubleClicks];
  TabStop := True;
  Font.Name := 'Cascadia Mono';
  // The height is given in design pixels: the VCL scales it to the monitor
  // when the control lands on a form. Font.Size would already apply the screen
  // resolution here, and the font would then be scaled a second time.
  Font.Height := -MulDiv(DefaultFontSize, DesignPixelsPerInch, PointsPerInch);
  Font.Quality := fqClearTypeNatural;

  FEmulator := TTermEmulator.Create(TTermSize.Create(InitialRows, InitialCols));
  FParser := TTermParser.Create(FEmulator);
  FParser.OnRespond := procedure(Data: string)
    begin
      SendToChild(Data);
    end;
  FParser.OnColorQuery := function(const ColorIndex: Integer; out QueryColor: Cardinal): Boolean
    begin
      const DefaultColor = TTermColor.CreateDefault;
      case ColorIndex of
        10: QueryColor := TTermPalette.ResolveForeground(DefaultColor);
        11: QueryColor := TTermPalette.ResolveBackground(DefaultColor);
      else
        Exit(False);
      end;
      Result := True;
    end;
  RefreshPalette;
  FDecoder := TTermUtf8Decoder.Create;
  FGlyphKnown := TDictionary<string, Boolean>.Create;
  FEnvironment := TStringList.Create;
  FCharWidth := 8;
  FCharHeight := 16;
  FScrollOffset := 0;
  FOnScrollbackChange := nil;
  FOnScrollbackPositionChange := nil;
end;

destructor TTerminal4DControl.Destroy;
begin
  Stop;
  FGlyphProbe.Free;
  FFrame.Free;
  FGlyphKnown.Free;
  FEnvironment.Free;
  FDecoder.Free;
  FParser.Free;
  FEmulator.Free;
  inherited Destroy;
end;

procedure TTerminal4DControl.Start(const Command: string; const WorkingDir: string);
begin
  if Assigned(FConPty) then
    Stop;

  UpdateMetrics;
  SyncSize;

  FSession := TTermSessionToken.Create;
  FBacklog := TTermOutputBacklog.Create(MaxPendingOutputChunks, MessageLoopPauseMs);
  FConPty := TTermConPty.Create;
  FConPty.Environment.Assign(FEnvironment);
  AttachSessionEvents(FSession, FBacklog);
  FConPty.Start(Command, VisibleCols, VisibleRows, WorkingDir);
end;

procedure TTerminal4DControl.AttachSessionEvents(const Session: ITermSessionToken; const Backlog: ITermOutputBacklog);
begin
  FConPty.OnData := procedure(const Data: TBytes)
    begin
      Backlog.Add;
      TThread.Queue(TThread.Current,
        procedure
        begin
          try
            if Session.Alive then
              HandleIncoming(Data);
          finally
            Backlog.Remove;
          end;
        end);
    end;
  FConPty.OnExit := procedure(const ExitCode: Cardinal)
    begin
      TThread.Queue(TThread.Current,
        procedure
        begin
          if not Session.Alive then
            Exit;

          HandleExit;
        end);
    end;
end;

procedure TTerminal4DControl.Stop;
begin
  if Assigned(FSession) then
  begin
    FSession.Revoke;
    FSession := nil;
  end;

  // The reading thread must keep emptying the pipe while the pseudo console
  // closes, so it may not wait for the main thread from here on.
  if Assigned(FBacklog) then
  begin
    FBacklog.Close;
    FBacklog := nil;
  end;

  if Assigned(FConPty) then
  begin
    FConPty.Free;
    FConPty := nil;
  end;
end;

function TTerminal4DControl.Running: Boolean;
begin
  Result := (Assigned(FConPty) and FConPty.Running);
end;

procedure TTerminal4DControl.HandleIncoming(const Data: TBytes);
begin
  var Text := FDecoder.Feed(Data);
  if Text = '' then
    Exit;

  var Before := FEmulator.ActiveBuffer.ScrollbackCount;
  FParser.Process(Text);

  var After := FEmulator.ActiveBuffer.ScrollbackCount;
  var IsScrolledBack := (FScrollOffset > 0);
  if IsScrolledBack then
  begin
    var Added := After - Before;
    FScrollOffset := Min(FScrollOffset + Added, After);
  end;

  if After <> Before then
    NotifyScrollbackChange;
  if IsScrolledBack then
    NotifyScrollbackPositionChange;

  InvalidateChangedRows;
  LetWaitingMessagesThrough;
end;

// Windows hands queued output to the main thread before keyboard, mouse and
// paint messages, so a child that keeps printing would keep those waiting.
procedure TTerminal4DControl.LetWaitingMessagesThrough;
begin
  const Waiting = HiWord(GetQueueStatus(QS_INPUT or QS_PAINT));
  const InputWaits = ((Waiting and QS_INPUT) <> 0);
  const PaintWaits = ((Waiting and QS_PAINT) <> 0);

  const Tick = TThread.GetTickCount64;
  const PaintIsDue = (PaintWaits and (Tick - FLastPaintPause >= PaintPauseIntervalMs));
  if PaintIsDue then
    FLastPaintPause := Tick;

  if Assigned(FBacklog) and (InputWaits or PaintIsDue) then
    FBacklog.Pause;
end;

procedure TTerminal4DControl.HandleExit;
begin
  Invalidate;
  if Assigned(FOnTerminated) then
    FOnTerminated(Self);
end;

procedure TTerminal4DControl.SendToChild(const Text: string);
begin
  if Assigned(FConPty) and FConPty.Running then
    FConPty.WriteText(Text);
end;

function TTerminal4DControl.TextBeforeCursor: string;
begin
  Result := FEmulator.ActiveBuffer.TextBeforeCursor;
end;

procedure TTerminal4DControl.SnapToBottom;
begin
  ScrollOffset := 0;
end;

procedure TTerminal4DControl.SetScrollOffset(const Value: Integer);
var
  lNewValue: Integer;
begin
  lNewValue := EnsureRange(Value, 0, GetScrollbackCount);
  if FScrollOffset = lNewValue then
    Exit;

  FScrollOffset := lNewValue;
  Invalidate;
  NotifyScrollbackPositionChange;
end;

procedure TTerminal4DControl.NotifyScrollbackChange;
begin
  if Assigned(FOnScrollbackChange) then
    FOnScrollbackChange(Self);
end;

procedure TTerminal4DControl.NotifyScrollbackPositionChange;
begin
  if Assigned(FOnScrollbackPositionChange) then
    FOnScrollbackPositionChange(Self);
end;

function TTerminal4DControl.GetScrollbackCount: Integer;
begin
  Result := FEmulator.ActiveBuffer.ScrollbackCount;
end;

function TTerminal4DControl.GetVisibleRowCount: Integer;
begin
  Result := VisibleRows;
end;

function TTerminal4DControl.TopVirtualRow: Integer;
begin
  Result := FEmulator.ActiveBuffer.ScrollbackCount - FScrollOffset;
end;

procedure TTerminal4DControl.UpdateMetrics;
begin
  Canvas.Font := Font;
  FCharWidth := Canvas.TextWidth('W');
  FCharHeight := Canvas.TextHeight('Wg');
  if FCharWidth < 1 then
    FCharWidth := 8;
  if FCharHeight < 1 then
    FCharHeight := 16;
end;

function TTerminal4DControl.VisibleCols: Integer;
begin
  Result := Max(1, ClientWidth div FCharWidth);
end;

function TTerminal4DControl.VisibleRows: Integer;
begin
  Result := Max(1, ClientHeight div FCharHeight);
end;

procedure TTerminal4DControl.SyncSize;
begin
  var NewSize := TTermSize.Create(VisibleRows, VisibleCols);
  FEmulator.Resize(NewSize);
  if Assigned(FConPty) and FConPty.Running then
    FConPty.Resize(NewSize.Cols, NewSize.Rows);
end;

procedure TTerminal4DControl.Resize;
begin
  inherited Resize;
  if not (csDesigning in ComponentState) then
  begin
    UpdateMetrics;
    SyncSize;
    ForgetFrame;
    Invalidate;
  end;
end;

// The control keeps the last painted frame in a bitmap and copies the part
// that Windows asks for to the window in one step. The VCL ignores
// DoubleBuffered in a remote desktop session, where painting the background
// and then every cell straight to the window shows half frames.
procedure TTerminal4DControl.PaintWindow(DC: HDC);
begin
  var Area := ClientRect;
  if Area.IsEmpty then
    Exit;

  PrepareFrame;
  inherited PaintWindow(FFrame.Canvas.Handle);

  var Clip: TRect;
  var ClipKind := GetClipBox(DC, Clip);
  var HasClip := (ClipKind <> ERROR) and (ClipKind <> NULLREGION);
  if HasClip then
    BitBlt(DC, Clip.Left, Clip.Top, Clip.Width, Clip.Height, FFrame.Canvas.Handle, Clip.Left, Clip.Top, SRCCOPY);
end;

procedure TTerminal4DControl.PrepareFrame;
begin
  if not Assigned(FFrame) then
    FFrame := TBitmap.Create;

  var Area := ClientRect;
  var IsResized := (FFrame.Width <> Area.Width) or (FFrame.Height <> Area.Height);
  if IsResized then
  begin
    FFrame.SetSize(Area.Width, Area.Height);
    ForgetFrame;
  end;
end;

procedure TTerminal4DControl.ForgetFrame;
begin
  FRowMarks := nil;
end;

function TTerminal4DControl.RowArea(const Row: Integer): TRect;
begin
  Result := TRect.Create(0, Row * FCharHeight, ClientWidth, Row * FCharHeight + FCharHeight);
end;

function TTerminal4DControl.ShownCursorRow: Integer;
begin
  var IsShown := FEmulator.CursorVisible and Focused and (FScrollOffset = 0);
  if IsShown then
    Result := FEmulator.ActiveBuffer.Cursor.Row
  else
    Result := NoRow;
end;

// A mark sums up everything that decides how a row looks: its cells, the
// selection and the cursor. A row whose mark equals the one of the frame is
// already painted. Zero is kept for a row that was never painted.
function TTerminal4DControl.RowMark(const Row: Integer): Integer;
begin
  var Buffer := FEmulator.ActiveBuffer;
  var VirtualRow := TopVirtualRow + Row;

  var CursorCol := NoRow;
  if Row = ShownCursorRow then
    CursorCol := Buffer.Cursor.Col;
  Result := THashBobJenkins.GetHashValue(CursorCol, SizeOf(CursorCol), MarkSeed);

  for var Col := 0 to Buffer.Size.Cols - 1 do
  begin
    var Cell := Buffer.VirtualCell(VirtualRow, Col);
    var IsSelected := IsCellSelected(VirtualRow, Col);

    Result := THashBobJenkins.GetHashValue(Cell.Style, SizeOf(Cell.Style), Result);
    Result := THashBobJenkins.GetHashValue(Cell.Width, SizeOf(Cell.Width), Result);
    Result := THashBobJenkins.GetHashValue(IsSelected, SizeOf(IsSelected), Result);
    if Cell.Text <> '' then
    begin
      var TextBytes := Length(Cell.Text) * SizeOf(Char);
      Result := THashBobJenkins.GetHashValue(Cell.Text[1], TextBytes, Result);
    end;
  end;

  if Result = UnpaintedMark then
    Result := MarkSeed;
end;

// Output from the child usually touches a few rows. Only those are handed to
// Windows for repainting, so a keystroke does not repaint and resend the
// whole terminal.
procedure TTerminal4DControl.InvalidateChangedRows;
begin
  if not HandleAllocated then
    Exit;

  var Rows := FEmulator.ActiveBuffer.Size.Rows;
  var HasFrame := (Length(FRowMarks) = Rows);
  if not HasFrame then
  begin
    Invalidate;
    Exit;
  end;

  for var Row := 0 to Rows - 1 do
  begin
    var Mark := RowMark(Row);
    var IsChanged := (Mark <> FRowMarks[Row]);
    if IsChanged then
    begin
      var Area := RowArea(Row);
      InvalidateRect(Handle, @Area, False);
    end;
  end;
end;

procedure TTerminal4DControl.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

procedure TTerminal4DControl.Paint;
begin
  Canvas.Font := Font;

  var Rows := FEmulator.ActiveBuffer.Size.Rows;
  var HasFrame := (Length(FRowMarks) = Rows);
  if not HasFrame then
  begin
    PaintBackground;
    FRowMarks := nil;
    SetLength(FRowMarks, Rows);
  end;

  for var Row := 0 to Rows - 1 do
  begin
    var Mark := RowMark(Row);
    var IsChanged := (Mark <> FRowMarks[Row]);
    if IsChanged then
    begin
      PaintRow(Row);
      FRowMarks[Row] := Mark;
    end;
  end;
end;

procedure TTerminal4DControl.RefreshPalette;
begin
  Color := DefaultBackgroundColor;
  FParser.SetColorScheme(TTermPalette.Scheme = TTermPaletteScheme.Dark);
  ForgetFrame;
  Invalidate;
end;

procedure TTerminal4DControl.PaintBackground;
begin
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := DefaultBackgroundColor;
  Canvas.FillRect(ClientRect);
end;

function TTerminal4DControl.DefaultForegroundColor: TColor;
begin
  const DefaultColor = TTermColor.CreateDefault;
  const Foreground = TTermPalette.ResolveForeground(DefaultColor);
  Result := TColor(Foreground);
end;

function TTerminal4DControl.DefaultBackgroundColor: TColor;
begin
  const DefaultColor = TTermColor.CreateDefault;
  const Background = TTermPalette.ResolveBackground(DefaultColor);
  Result := TColor(Background);
end;

function BlendColorref(const AForeground: Cardinal; const ABackground: Cardinal;
  const AForegroundWeight: Double): Cardinal;
begin
  var BackgroundWeight := 1 - AForegroundWeight;
  var Red   := Round((AForeground and $FF) * AForegroundWeight + (ABackground and $FF) * BackgroundWeight);
  var Green := Round(((AForeground shr 8) and $FF) * AForegroundWeight + ((ABackground shr 8) and $FF) * BackgroundWeight);
  var Blue  := Round(((AForeground shr 16) and $FF) * AForegroundWeight + ((ABackground shr 16) and $FF) * BackgroundWeight);
  Result := Cardinal(Red) or (Cardinal(Green) shl 8) or (Cardinal(Blue) shl 16);
end;

procedure TTerminal4DControl.PaintRow(const Row: Integer);
begin
  var Buffer := FEmulator.ActiveBuffer;
  var VirtualRow := TopVirtualRow + Row;

  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := DefaultBackgroundColor;
  var Area := RowArea(Row);
  Canvas.FillRect(Area);
  Canvas.Font.Style := [];

  for var Col := 0 to Buffer.Size.Cols - 1 do
  begin
    var Cell := Buffer.VirtualCell(VirtualRow, Col);
    if Cell.IsSpacer then
      Continue;

    var Foreground := TTermPalette.ResolveForeground(Cell.Style.Foreground);
    var Background := TTermPalette.ResolveBackground(Cell.Style.Background);

    var IsInverse := (TTermAttribute.Inverse in Cell.Style.Attributes);
    var IsSelected := IsCellSelected(VirtualRow, Col);
    var ShouldSwap := (IsInverse xor IsSelected);
    if ShouldSwap then
    begin
      var Swap := Foreground;
      Foreground := Background;
      Background := Swap;
    end;

    // Faint (SGR 2) has no palette slot; fade the resolved foreground halfway
    // toward its background so dim text reads as dim in both schemes.
    if TTermAttribute.Faint in Cell.Style.Attributes then
      Foreground := BlendColorref(Foreground, Background, 0.5);

    var CellWidth := FCharWidth;
    if Cell.Width = 2 then
      CellWidth := FCharWidth * 2;

    var Rect := TRect.Create(Col * FCharWidth, Row * FCharHeight,
      Col * FCharWidth + CellWidth, Row * FCharHeight + FCharHeight);
    Canvas.Brush.Style := bsSolid;
    Canvas.Brush.Color := TColor(Background);
    Canvas.FillRect(Rect);

    var HasGlyph := (not Cell.IsEmpty);
    var IsHidden := (TTermAttribute.Hidden in Cell.Style.Attributes);
    if HasGlyph and not IsHidden then
    begin
      ApplyFontStyle(Cell);
      Canvas.Font.Color := TColor(Foreground);
      Canvas.Brush.Style := bsClear;

      // Cascadia Mono misses several glyphs TUI apps rely on (e.g. U+23BF);
      // GDI TextOut does no font fallback, so render those cells with a
      // symbol font instead of a placeholder box.
      var UseFallbackFont := not PrimaryFontHasGlyphs(Cell.Text);
      if UseFallbackFont then
        Canvas.Font.Name := FallbackFontName;

      Canvas.TextOut(Rect.Left, Rect.Top, Cell.Text);

      if UseFallbackFont then
        Canvas.Font.Name := Font.Name;
    end;
  end;

  if Row = ShownCursorRow then
    PaintCursor;
end;

function TTerminal4DControl.PrimaryFontHasGlyphs(const Text: string): Boolean;
begin
  if Text = '' then
    Exit(True);

  var AllAscii := True;
  for var Ch in Text do
    if Ch > #$007F then
    begin
      AllAscii := False;
      Break;
    end;
  if AllAscii then
    Exit(True);

  if FGlyphKnown.TryGetValue(Text, Result) then
    Exit;

  if not Assigned(FGlyphProbe) then
  begin
    FGlyphProbe := TBitmap.Create;
    FGlyphProbe.SetSize(4, 4);
  end;

  // TextWidth forces the font into the probe DC so GetGlyphIndicesW checks
  // against the right typeface.
  FGlyphProbe.Canvas.Font := Font;
  FGlyphProbe.Canvas.TextWidth(' ');

  var Indices: TArray<Word>;
  SetLength(Indices, Length(Text));
  var Converted := GetGlyphIndicesW(FGlyphProbe.Canvas.Handle, PChar(Text), Length(Text),
    @Indices[0], GGI_MARK_NONEXISTING_GLYPHS);

  Result := (Converted <> GDI_ERROR);
  if Result then
    for var Index in Indices do
      if Index = $FFFF then
      begin
        Result := False;
        Break;
      end;

  const IsCacheFull = (FGlyphKnown.Count >= MaxGlyphCacheEntries);
  if IsCacheFull then
    FGlyphKnown.Clear;
  FGlyphKnown.Add(Text, Result);
end;

procedure TTerminal4DControl.ApplyFontStyle(const Cell: TTermCell);
begin
  var Styles: TFontStyles := [];
  if TTermAttribute.Bold in Cell.Style.Attributes then
    Include(Styles, fsBold);
  if TTermAttribute.Italic in Cell.Style.Attributes then
    Include(Styles, fsItalic);
  if TTermAttribute.Underline in Cell.Style.Attributes then
    Include(Styles, fsUnderline);
  if TTermAttribute.StrikeThrough in Cell.Style.Attributes then
    Include(Styles, fsStrikeOut);
  Canvas.Font.Style := Styles;
end;

procedure TTerminal4DControl.PaintCursor;
begin
  if not FEmulator.CursorVisible then
    Exit;
  if not Focused then
    Exit;
  if FScrollOffset <> 0 then
    Exit;

  var Buffer := FEmulator.ActiveBuffer;
  var Cursor := Buffer.Cursor;
  var Rect := TRect.Create(Cursor.Col * FCharWidth, Cursor.Row * FCharHeight,
    Cursor.Col * FCharWidth + FCharWidth, Cursor.Row * FCharHeight + FCharHeight);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := DefaultForegroundColor;
  Canvas.FillRect(Rect);

  var Cell := Buffer.GetCell(Cursor);
  if not Cell.IsEmpty then
  begin
    ApplyFontStyle(Cell);
    Canvas.Font.Color := DefaultBackgroundColor;
    Canvas.Brush.Style := bsClear;
    Canvas.TextOut(Rect.Left, Rect.Top, Cell.Text);
  end;
end;

procedure TTerminal4DControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if HandleClipboardShortcut(Key, Shift) then
  begin
    Key := 0;
    Exit;
  end;

  var Sequence := TTermKeyMap.TranslateKeyDown(Key, Shift);
  if Sequence <> '' then
  begin
    SnapToBottom;
    SendToChild(Sequence);
    Key := 0;
  end;
end;

procedure TTerminal4DControl.KeyPress(var Key: Char);
begin
  var IsControlChar := (Key < ' ');
  if IsControlChar then
    Exit;

  SnapToBottom;
  SendToChild(Key);
  Key := #0;
end;

function TTerminal4DControl.HandleClipboardShortcut(const Key: Word; const Shift: TShiftState): Boolean;
begin
  // AltGr arrives as Ctrl+Alt; never treat those as clipboard shortcuts or
  // keyboard layouts with AltGr combos would lose characters.
  if ssAlt in Shift then
    Exit(False);

  var IsCopyCombo := ((ssCtrl in Shift) and (ssShift in Shift) and (Key = Ord('C')));
  var IsCopySelection := ((ssCtrl in Shift) and (Key = Ord('C')) and FHasSelection);
  var IsPasteCombo := ((ssCtrl in Shift) and (Key = Ord('V')));
  var IsPasteInsert := ((ssShift in Shift) and (Key = VK_INSERT));

  if IsCopyCombo or IsCopySelection then
  begin
    CopySelection;
    FHasSelection := False;
    Invalidate;
    Exit(True);
  end;

  if IsPasteCombo or IsPasteInsert then
  begin
    PasteClipboard;
    Exit(True);
  end;

  Result := False;
end;

function TTerminal4DControl.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
begin
  var IsZoom := (ssCtrl in Shift);
  if IsZoom then
  begin
    if WheelDelta > 0 then
      AdjustFontSize(1)
    else
      AdjustFontSize(-1);
    Exit(True);
  end;

  if AppWantsMouse(Shift) then
  begin
    var Point := ScreenToClient(MousePos);
    var WheelCode := 65;
    if WheelDelta > 0 then
      WheelCode := 64;
    var Notches := Max(1, Abs(WheelDelta) div 120);
    for var Notch := 1 to Notches do
    begin
      ReportMouse(WheelCode, Point.X, Point.Y, True, False);
    end;
    Exit(True);
  end;

  if WheelDelta > 0 then
    ScrollOffset := FScrollOffset + WheelLines
  else
    ScrollOffset := FScrollOffset - WheelLines;
  Result := True;
end;

function TTerminal4DControl.AppWantsMouse(const Shift: TShiftState): Boolean;
begin
  Result := (FParser.MouseReport and not (ssShift in Shift));
end;

function TTerminal4DControl.MouseButtonCode(const Button: TMouseButton): Integer;
begin
  case Button of
    TMouseButton.mbLeft: Result := 0;
    TMouseButton.mbMiddle: Result := 1;
    TMouseButton.mbRight: Result := 2;
  else
    Result := 0;
  end;
end;

function TTerminal4DControl.ButtonCodeFromShift(const Shift: TShiftState): Integer;
begin
  if ssLeft in Shift then
    Result := 0
  else if ssMiddle in Shift then
    Result := 1
  else if ssRight in Shift then
    Result := 2
  else
    Result := 3;
end;

procedure TTerminal4DControl.ReportMouse(const ButtonCode: Integer; const X: Integer; const Y: Integer; const Pressed: Boolean; const Motion: Boolean);
begin
  var Col := EnsureRange(X div FCharWidth, 0, FEmulator.ActiveBuffer.Size.Cols - 1) + 1;
  var Row := EnsureRange(Y div FCharHeight, 0, FEmulator.ActiveBuffer.Size.Rows - 1) + 1;

  var Code := ButtonCode;
  if Motion then
    Code := Code + 32;

  if FParser.MouseSgr then
  begin
    var Final := 'M';
    if not Pressed then
      Final := 'm';
    SendToChild(Format('%s[<%d;%d;%d%s', [#27, Code, Col, Row, Final]));
  end
  else
  begin
    var LegacyCode := Code;
    if not Pressed then
      LegacyCode := 3;
    SendToChild(#27'[M' + Chr(32 + LegacyCode) + Chr(32 + Col) + Chr(32 + Row));
  end;
end;

procedure TTerminal4DControl.AdjustFontSize(const Delta: Integer);
begin
  SetFontSize(Font.Size + Delta);
end;

function TTerminal4DControl.GetFontSize: Integer;
begin
  Result := Font.Size;
end;

procedure TTerminal4DControl.SetFontSize(const Value: Integer);
begin
  var NewSize := EnsureRange(Value, MinFontSize, MaxFontSize);
  if NewSize = Font.Size then
    Exit;
  Font.Size := NewSize;
  UpdateMetrics;
  SyncSize;
  ForgetFrame;
  Invalidate;
end;

procedure TTerminal4DControl.SetEnvironment(const Value: TStrings);
begin
  FEnvironment.Assign(Value);
end;

function TTerminal4DControl.PositionFromPoint(const X: Integer; const Y: Integer): TTermPosition;
begin
  var DisplayRow := EnsureRange(Y div FCharHeight, 0, FEmulator.ActiveBuffer.Size.Rows - 1);
  var DisplayCol := EnsureRange(X div FCharWidth, 0, FEmulator.ActiveBuffer.Size.Cols - 1);
  Result := TTermPosition.Create(TopVirtualRow + DisplayRow, DisplayCol);
end;

procedure TTerminal4DControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X: Integer; Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  SetFocus;

  if AppWantsMouse(Shift) then
  begin
    ReportMouse(MouseButtonCode(Button), X, Y, True, False);
    Exit;
  end;

  if Button = TMouseButton.mbLeft then
  begin
    FSelectionActive := True;
    FHasSelection := False;
    FSelectionAnchor := PositionFromPoint(X, Y);
    FSelectionEnd := FSelectionAnchor;
    Invalidate;
  end
  else if Button = TMouseButton.mbRight then
    PasteClipboard;
end;

procedure TTerminal4DControl.MouseMove(Shift: TShiftState; X: Integer; Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);

  if AppWantsMouse(Shift) then
  begin
    var HasButtonDown := ((ssLeft in Shift) or (ssMiddle in Shift) or (ssRight in Shift));
    if FParser.MouseDrag and HasButtonDown then
      ReportMouse(ButtonCodeFromShift(Shift), X, Y, True, True);
    Exit;
  end;

  if not FSelectionActive then
    Exit;

  FSelectionEnd := PositionFromPoint(X, Y);
  FHasSelection := (FSelectionEnd.Row <> FSelectionAnchor.Row) or (FSelectionEnd.Col <> FSelectionAnchor.Col);
  Invalidate;
end;

procedure TTerminal4DControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X: Integer; Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);

  if AppWantsMouse(Shift) then
  begin
    ReportMouse(MouseButtonCode(Button), X, Y, False, False);
    Exit;
  end;

  if Button = TMouseButton.mbLeft then
    FSelectionActive := False;
end;

procedure TTerminal4DControl.NormalizeSelection(out StartPos: TTermPosition; out EndPos: TTermPosition);
begin
  var AnchorFirst := (FSelectionAnchor.Row < FSelectionEnd.Row) or
    ((FSelectionAnchor.Row = FSelectionEnd.Row) and (FSelectionAnchor.Col <= FSelectionEnd.Col));
  if AnchorFirst then
  begin
    StartPos := FSelectionAnchor;
    EndPos := FSelectionEnd;
  end
  else
  begin
    StartPos := FSelectionEnd;
    EndPos := FSelectionAnchor;
  end;
end;

function TTerminal4DControl.IsCellSelected(const VirtualRow: Integer; const Col: Integer): Boolean;
begin
  if not FHasSelection then
    Exit(False);

  var StartPos: TTermPosition;
  var EndPos: TTermPosition;
  NormalizeSelection(StartPos, EndPos);

  var AfterStart := (VirtualRow > StartPos.Row) or ((VirtualRow = StartPos.Row) and (Col >= StartPos.Col));
  var BeforeEnd := (VirtualRow < EndPos.Row) or ((VirtualRow = EndPos.Row) and (Col <= EndPos.Col));
  Result := (AfterStart and BeforeEnd);
end;

procedure TTerminal4DControl.CopySelection;
begin
  if not FHasSelection then
    Exit;

  var StartPos: TTermPosition;
  var EndPos: TTermPosition;
  NormalizeSelection(StartPos, EndPos);

  var Buffer := FEmulator.ActiveBuffer;
  var Lines := TStringList.Create;
  try
    for var VirtualRow := StartPos.Row to EndPos.Row do
    begin
      var FromCol := 0;
      if VirtualRow = StartPos.Row then
        FromCol := StartPos.Col;
      var ToCol := Buffer.Size.Cols - 1;
      if VirtualRow = EndPos.Row then
        ToCol := EndPos.Col;

      var Line := '';
      for var Col := FromCol to ToCol do
      begin
        var Cell := Buffer.VirtualCell(VirtualRow, Col);
        if Cell.IsSpacer then
          Continue;
        if Cell.IsEmpty then
          Line := Line + ' '
        else
          Line := Line + Cell.Text;
      end;
      Lines.Add(TrimRight(Line));
    end;
    Clipboard.AsText := Lines.Text;
  finally
    Lines.Free;
  end;
end;

procedure TTerminal4DControl.PasteClipboard;
begin
  if not Clipboard.HasFormat(CF_UNICODETEXT) then
    Exit;

  var Text := Clipboard.AsText;
  if Text = '' then
    Exit;

  SnapToBottom;
  const PasteInput = TTermKeyMap.PreparePaste(Text, FParser.BracketedPaste);
  SendToChild(PasteInput);
end;

procedure TTerminal4DControl.WMGetDlgCode(var Message: TWMGetDlgCode);
begin
  inherited;
  Message.Result := Message.Result or DLGC_WANTARROWS or DLGC_WANTCHARS or DLGC_WANTTAB or DLGC_WANTALLKEYS;
end;

end.
