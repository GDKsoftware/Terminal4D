unit Terminal4D.Vcl.Palette;

{$SCOPEDENUMS ON}

interface

uses
  Terminal4D.Core.Defines;

type
  TTermPaletteScheme = (Dark, Light);

  // Resolves logical terminal colors to Windows COLORREF values ($00BBGGRR).
  TTermPalette = record
  private const
    DarkForegroundColor = $00E0E0E0;
    DarkBackgroundColor = $000C0C0C;
    LightForegroundColor = $00333333;
    LightBackgroundColor = $00FFFFFF;
  private
    class var FScheme: TTermPaletteScheme;
    class var FHasOwnDefaults: Boolean;
    class var FOwnForeground: Cardinal;
    class var FOwnBackground: Cardinal;
    class function SchemeForeground: Cardinal; static;
    class function SchemeBackground: Cardinal; static;
    class function StandardColor(const Index: Byte): Cardinal; static;
    class function CubeLevel(const Step: Integer): Byte; static;
    class function CubeColor(const Index: Byte): Cardinal; static;
    class function GrayscaleColor(const Index: Byte): Cardinal; static;
    class function IndexedColor(const Index: Byte): Cardinal; static;
    class function Rgb(const Red: Byte; const Green: Byte; const Blue: Byte): Cardinal; static;
  public
    class function ResolveForeground(const Color: TTermColor): Cardinal; static;
    class function ResolveBackground(const Color: TTermColor): Cardinal; static;

    // Active color scheme for all terminal controls; repaint visible controls
    // (TTerminal4DControl.RefreshPalette) after changing it.
    class property Scheme: TTermPaletteScheme read FScheme write FScheme;

    // Replaces the default foreground and background of the active scheme, as
    // COLORREF values, until UseSchemeDefaults; the indexed colors still come
    // from the scheme. Repaint visible controls afterwards, as for Scheme.
    class procedure UseDefaults(const Foreground: Cardinal; const Background: Cardinal); static;
    class procedure UseSchemeDefaults; static;
  end;

implementation

class function TTermPalette.Rgb(const Red: Byte; const Green: Byte; const Blue: Byte): Cardinal;
begin
  Result := Red or (Green shl 8) or (Blue shl 16);
end;

class function TTermPalette.StandardColor(const Index: Byte): Cardinal;
const
  // Windows Terminal "Campbell" scheme, stored as COLORREF ($00BBGGRR).
  DarkTable: array[0..15] of Cardinal = (
    $000C0C0C, $001F0FC5, $000EA113, $00009CC1,
    $00DA3700, $00981788, $00DD963A, $00CCCCCC,
    $00767676, $005648E7, $000CC616, $00A5F1F9,
    $00FF783B, $009E00B4, $00D6D661, $00F2F2F2);
  // VS Code "Light+" ANSI scheme: darkened variants that stay readable on a
  // white background (the Campbell colors are tuned for a dark background).
  // In a light scheme the "bright" grays swap roles: bright-black (index 8) is
  // the dim/secondary tone and must be a soft light-gray, while bright-white
  // (index 15) is the emphasis tone and must be near-black to stay readable on
  // white. The Campbell defaults have these the wrong way round for light.
  LightTable: array[0..15] of Cardinal = (
    $00000000, $003131CD, $0000BC00, $00009894,
    $00A55104, $00BC05BC, $00BC9805, $00555555,
    $008A8A8A, $003131CD, $0014CE14, $0000BAB5,
    $00A55104, $00BC05BC, $00BC9805, $00262626);
begin
  if FScheme = TTermPaletteScheme.Light then
    Result := LightTable[Index]
  else
    Result := DarkTable[Index];
end;

class function TTermPalette.CubeLevel(const Step: Integer): Byte;
const
  Levels: array[0..5] of Byte = (0, 95, 135, 175, 215, 255);
begin
  Result := Levels[Step];
end;

class function TTermPalette.CubeColor(const Index: Byte): Cardinal;
begin
  var Offset := Index - 16;
  var R := Offset div 36;
  var G := (Offset div 6) mod 6;
  var B := Offset mod 6;
  Result := Rgb(CubeLevel(R), CubeLevel(G), CubeLevel(B));
end;

class function TTermPalette.GrayscaleColor(const Index: Byte): Cardinal;
begin
  var Level := 8 + (Index - 232) * 10;
  // The 24-step ramp runs dark to light; on a white background near-white grays
  // become unreadable, so mirror the ramp to run light to dark in a light scheme.
  if FScheme = TTermPaletteScheme.Light then
    Level := 255 - Level;
  const LevelByte = Byte(Level);
  Result := Rgb(LevelByte, LevelByte, LevelByte);
end;

class function TTermPalette.IndexedColor(const Index: Byte): Cardinal;
begin
  if Index < 16 then
    Result := StandardColor(Index)
  else if Index < 232 then
    Result := CubeColor(Index)
  else
    Result := GrayscaleColor(Index);
end;

class function TTermPalette.ResolveForeground(const Color: TTermColor): Cardinal;
begin
  case Color.Kind of
    TTermColorKind.Indexed: Result := IndexedColor(Color.Index);
    TTermColorKind.TrueColor: Result := Rgb(Color.Red, Color.Green, Color.Blue);
  else
    Result := SchemeForeground;
  end;

  const IsOwnDefault = FHasOwnDefaults and (Color.Kind = TTermColorKind.Default);
  if IsOwnDefault then
    Result := FOwnForeground;
end;

class function TTermPalette.ResolveBackground(const Color: TTermColor): Cardinal;
begin
  case Color.Kind of
    TTermColorKind.Indexed: Result := IndexedColor(Color.Index);
    TTermColorKind.TrueColor: Result := Rgb(Color.Red, Color.Green, Color.Blue);
  else
    Result := SchemeBackground;
  end;

  const IsOwnDefault = FHasOwnDefaults and (Color.Kind = TTermColorKind.Default);
  if IsOwnDefault then
    Result := FOwnBackground;
end;

class function TTermPalette.SchemeForeground: Cardinal;
begin
  if FScheme = TTermPaletteScheme.Light then
    Result := LightForegroundColor
  else
    Result := DarkForegroundColor;
end;

class function TTermPalette.SchemeBackground: Cardinal;
begin
  if FScheme = TTermPaletteScheme.Light then
    Result := LightBackgroundColor
  else
    Result := DarkBackgroundColor;
end;

class procedure TTermPalette.UseDefaults(const Foreground: Cardinal; const Background: Cardinal);
begin
  FOwnForeground  := Foreground;
  FOwnBackground  := Background;
  FHasOwnDefaults := True;
end;

class procedure TTermPalette.UseSchemeDefaults;
begin
  FHasOwnDefaults := False;
end;

end.
