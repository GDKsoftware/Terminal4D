unit Terminal4D.Core.Defines;

{$SCOPEDENUMS ON}

interface

uses
  System.SysUtils;

type
  ETerminal4D = class(Exception);
  ETermInvalidSize = class(ETerminal4D);
  ETermInvalidPosition = class(ETerminal4D);

  TTermColorKind = (Default, Indexed, TrueColor);

  TTermColor = record
    Kind: TTermColorKind;
    Index: Byte;
    Red: Byte;
    Green: Byte;
    Blue: Byte;

    class function CreateDefault: TTermColor; static;
    class function CreateIndexed(const Index: Byte): TTermColor; static;
    class function CreateRGB(const Red: Byte; const Green: Byte; const Blue: Byte): TTermColor; static;
    class operator Equal(const Left: TTermColor; const Right: TTermColor): Boolean;
    class operator NotEqual(const Left: TTermColor; const Right: TTermColor): Boolean;
  end;

  TTermAttribute = (Bold, Faint, Italic, Underline, Blink, Inverse, Hidden, StrikeThrough);
  TTermAttributes = set of TTermAttribute;

  TTermCellStyle = record
    Foreground: TTermColor;
    Background: TTermColor;
    Attributes: TTermAttributes;

    class function CreateDefault: TTermCellStyle; static;
  end;

  TTermCell = record
    Text: string;
    Style: TTermCellStyle;
    Width: Byte;

    class function CreateEmpty: TTermCell; static;
    class function CreateBlank(const Style: TTermCellStyle): TTermCell; static;
    class function CreateSpacer(const Style: TTermCellStyle): TTermCell; static;
    function IsEmpty: Boolean;
    function IsSpacer: Boolean;
  end;

  TTermPosition = record
    Row: Integer;
    Col: Integer;

    class function Create(const Row: Integer; const Col: Integer): TTermPosition; static;
  end;

  TTermSize = record
    Rows: Integer;
    Cols: Integer;

    class function Create(const Rows: Integer; const Cols: Integer): TTermSize; static;
  end;

  TTermSavedCursor = record
    Position: TTermPosition;
    Style: TTermCellStyle;
    HasValue: Boolean;
  end;

implementation

class function TTermColor.CreateDefault: TTermColor;
begin
  Result := System.Default(TTermColor);
  Result.Kind := TTermColorKind.Default;
end;

class function TTermColor.CreateIndexed(const Index: Byte): TTermColor;
begin
  Result := System.Default(TTermColor);
  Result.Kind := TTermColorKind.Indexed;
  Result.Index := Index;
end;

class function TTermColor.CreateRGB(const Red: Byte; const Green: Byte; const Blue: Byte): TTermColor;
begin
  Result := System.Default(TTermColor);
  Result.Kind := TTermColorKind.TrueColor;
  Result.Red := Red;
  Result.Green := Green;
  Result.Blue := Blue;
end;

class operator TTermColor.Equal(const Left: TTermColor; const Right: TTermColor): Boolean;
begin
  var SameKind := (Left.Kind = Right.Kind);
  var SameIndex := (Left.Index = Right.Index);
  var SameRGB := ((Left.Red = Right.Red) and (Left.Green = Right.Green) and (Left.Blue = Right.Blue));
  Result := (SameKind and SameIndex and SameRGB);
end;

class operator TTermColor.NotEqual(const Left: TTermColor; const Right: TTermColor): Boolean;
begin
  Result := not (Left = Right);
end;

class function TTermCellStyle.CreateDefault: TTermCellStyle;
begin
  Result.Foreground := TTermColor.CreateDefault;
  Result.Background := TTermColor.CreateDefault;
  Result.Attributes := [];
end;

class function TTermCell.CreateEmpty: TTermCell;
begin
  Result.Text := '';
  Result.Style := TTermCellStyle.CreateDefault;
  Result.Width := 1;
end;

class function TTermCell.CreateBlank(const Style: TTermCellStyle): TTermCell;
begin
  Result.Text := '';
  Result.Style := Style;
  Result.Width := 1;
end;

class function TTermCell.CreateSpacer(const Style: TTermCellStyle): TTermCell;
begin
  Result.Text := '';
  Result.Style := Style;
  Result.Width := 0;
end;

function TTermCell.IsEmpty: Boolean;
begin
  Result := Text.IsEmpty;
end;

function TTermCell.IsSpacer: Boolean;
begin
  Result := (Width = 0);
end;

class function TTermPosition.Create(const Row: Integer; const Col: Integer): TTermPosition;
begin
  Result.Row := Row;
  Result.Col := Col;
end;

class function TTermSize.Create(const Rows: Integer; const Cols: Integer): TTermSize;
begin
  Result.Rows := Rows;
  Result.Cols := Cols;
end;

end.
