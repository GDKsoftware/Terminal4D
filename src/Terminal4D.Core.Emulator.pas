unit Terminal4D.Core.Emulator;

{$SCOPEDENUMS ON}

interface

uses
  Terminal4D.Core.Defines,
  Terminal4D.Core.ScreenBuffer;

type
  TTermEmulator = class
  private
    FPrimary: TTermScreenBuffer;
    FAlternate: TTermScreenBuffer;
    FActive: TTermScreenBuffer;
    FUsingAlternate: Boolean;
    FCursorVisible: Boolean;
    FCurrentStyle: TTermCellStyle;
    FSavedPrimary: TTermSavedCursor;
    FSavedAlternate: TTermSavedCursor;

    function ActiveSaved: TTermSavedCursor;
    procedure StoreActiveSaved(const Value: TTermSavedCursor);
    procedure SwitchTo(const UseAlternate: Boolean);

  public
    constructor Create(const Size: TTermSize);
    destructor Destroy; override;

    procedure SaveCursor;
    procedure RestoreCursor;
    procedure SetAlternateScreen(const Enable: Boolean);
    procedure SetAlternateScreenSimple(const Enable: Boolean);
    procedure Resize(const NewSize: TTermSize);
    procedure Reset;

    property ActiveBuffer: TTermScreenBuffer read FActive;
    property PrimaryBuffer: TTermScreenBuffer read FPrimary;
    property AlternateBuffer: TTermScreenBuffer read FAlternate;
    property UsingAlternate: Boolean read FUsingAlternate;
    property CursorVisible: Boolean read FCursorVisible write FCursorVisible;
    property CurrentStyle: TTermCellStyle read FCurrentStyle write FCurrentStyle;
  end;

implementation

uses
  System.Math;

constructor TTermEmulator.Create(const Size: TTermSize);
begin
  inherited Create;
  FPrimary := TTermScreenBuffer.Create(Size);
  FAlternate := TTermScreenBuffer.Create(Size);
  FAlternate.HistoryEnabled := False;
  FActive := FPrimary;
  FUsingAlternate := False;
  FCursorVisible := True;
  FCurrentStyle := TTermCellStyle.CreateDefault;
end;

destructor TTermEmulator.Destroy;
begin
  FPrimary.Free;
  FAlternate.Free;
  inherited Destroy;
end;

function TTermEmulator.ActiveSaved: TTermSavedCursor;
begin
  if FUsingAlternate then
    Result := FSavedAlternate
  else
    Result := FSavedPrimary;
end;

procedure TTermEmulator.StoreActiveSaved(const Value: TTermSavedCursor);
begin
  if FUsingAlternate then
    FSavedAlternate := Value
  else
    FSavedPrimary := Value;
end;

procedure TTermEmulator.SaveCursor;
begin
  var Saved: TTermSavedCursor;
  Saved.Position := FActive.Cursor;
  Saved.Style := FCurrentStyle;
  Saved.HasValue := True;
  StoreActiveSaved(Saved);
end;

procedure TTermEmulator.RestoreCursor;
begin
  var Saved := ActiveSaved;
  if Saved.HasValue then
  begin
    var TargetRow := EnsureRange(Saved.Position.Row, 0, FActive.Size.Rows - 1);
    var TargetCol := EnsureRange(Saved.Position.Col, 0, FActive.Size.Cols - 1);
    FActive.MoveCursorTo(TTermPosition.Create(TargetRow, TargetCol));
    FCurrentStyle := Saved.Style;
  end
  else
    FActive.MoveCursorTo(TTermPosition.Create(0, 0));
end;

procedure TTermEmulator.SwitchTo(const UseAlternate: Boolean);
begin
  FUsingAlternate := UseAlternate;
  if UseAlternate then
    FActive := FAlternate
  else
    FActive := FPrimary;
end;

procedure TTermEmulator.SetAlternateScreen(const Enable: Boolean);
begin
  if Enable = FUsingAlternate then
    Exit;

  if Enable then
  begin
    SaveCursor;
    SwitchTo(True);
    FAlternate.Clear(TTermCellStyle.CreateDefault);
    FAlternate.MoveCursorTo(TTermPosition.Create(0, 0));
  end
  else
  begin
    SwitchTo(False);
    RestoreCursor;
  end;
end;

procedure TTermEmulator.SetAlternateScreenSimple(const Enable: Boolean);
begin
  if Enable = FUsingAlternate then
    Exit;
  SwitchTo(Enable);
  if Enable then
    FAlternate.Clear(TTermCellStyle.CreateDefault);
end;

procedure TTermEmulator.Resize(const NewSize: TTermSize);
begin
  FPrimary.Resize(NewSize);
  FAlternate.Resize(NewSize);
end;

procedure TTermEmulator.Reset;
begin
  SwitchTo(False);
  FPrimary.Clear(TTermCellStyle.CreateDefault);
  FAlternate.Clear(TTermCellStyle.CreateDefault);
  FPrimary.ResetScrollRegion;
  FAlternate.ResetScrollRegion;
  FPrimary.MoveCursorTo(TTermPosition.Create(0, 0));
  FAlternate.MoveCursorTo(TTermPosition.Create(0, 0));
  FPrimary.AutoWrap := True;
  FAlternate.AutoWrap := True;
  FCursorVisible := True;
  FCurrentStyle := TTermCellStyle.CreateDefault;
  FSavedPrimary := System.Default(TTermSavedCursor);
  FSavedAlternate := System.Default(TTermSavedCursor);
end;

end.
