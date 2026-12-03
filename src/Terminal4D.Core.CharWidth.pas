unit Terminal4D.Core.CharWidth;

interface

type
  TTermCharWidth = record
  private
    class function InRange(const Value: Integer; const Low: Integer; const High: Integer): Boolean; static; inline;
  public
    class function Measure(const Codepoint: Integer): Integer; static;
    class function IsCombining(const Codepoint: Integer): Boolean; static;
    class function IsWide(const Codepoint: Integer): Boolean; static;
    class function CodepointAt(const Text: string; const Index: Integer; out UnitsConsumed: Integer): Integer; static;
  end;

implementation

class function TTermCharWidth.InRange(const Value: Integer; const Low: Integer; const High: Integer): Boolean;
begin
  Result := ((Value >= Low) and (Value <= High));
end;

class function TTermCharWidth.IsCombining(const Codepoint: Integer): Boolean;
begin
  Result :=
    InRange(Codepoint, $0300, $036F) or
    InRange(Codepoint, $0483, $0489) or
    InRange(Codepoint, $0591, $05BD) or
    InRange(Codepoint, $0610, $061A) or
    InRange(Codepoint, $064B, $065F) or
    InRange(Codepoint, $06D6, $06DC) or
    InRange(Codepoint, $06DF, $06E4) or
    InRange(Codepoint, $0730, $074A) or
    InRange(Codepoint, $07EB, $07F3) or
    InRange(Codepoint, $0E31, $0E3A) or
    InRange(Codepoint, $200B, $200F) or
    InRange(Codepoint, $202A, $202E) or
    InRange(Codepoint, $2060, $2064) or
    InRange(Codepoint, $20D0, $20FF) or
    InRange(Codepoint, $FE00, $FE0F) or
    InRange(Codepoint, $FE20, $FE2F) or
    (Codepoint = $FEFF) or
    InRange(Codepoint, $E0100, $E01EF);
end;

class function TTermCharWidth.IsWide(const Codepoint: Integer): Boolean;
begin
  Result :=
    InRange(Codepoint, $1100, $115F) or
    InRange(Codepoint, $2329, $232A) or
    InRange(Codepoint, $2E80, $303E) or
    InRange(Codepoint, $3041, $33FF) or
    InRange(Codepoint, $3400, $4DBF) or
    InRange(Codepoint, $4E00, $9FFF) or
    InRange(Codepoint, $A000, $A4CF) or
    InRange(Codepoint, $AC00, $D7A3) or
    InRange(Codepoint, $F900, $FAFF) or
    InRange(Codepoint, $FE10, $FE19) or
    InRange(Codepoint, $FE30, $FE6F) or
    InRange(Codepoint, $FF00, $FF60) or
    InRange(Codepoint, $FFE0, $FFE6) or
    InRange(Codepoint, $1B000, $1B16F) or
    InRange(Codepoint, $1F300, $1FAFF) or
    InRange(Codepoint, $20000, $3FFFD);
end;

class function TTermCharWidth.Measure(const Codepoint: Integer): Integer;
begin
  var IsControl := ((Codepoint < 32) or ((Codepoint >= $7F) and (Codepoint < $A0)));
  if IsControl then
    Exit(0);
  if IsCombining(Codepoint) then
    Exit(0);
  if IsWide(Codepoint) then
    Exit(2);
  Result := 1;
end;

class function TTermCharWidth.CodepointAt(const Text: string; const Index: Integer; out UnitsConsumed: Integer): Integer;
begin
  var First := Ord(Text[Index]);
  var IsHighSurrogate := ((First >= $D800) and (First <= $DBFF));
  var HasTrailing := (Index < Length(Text));
  if IsHighSurrogate and HasTrailing then
  begin
    var Second := Ord(Text[Index + 1]);
    var IsLowSurrogate := ((Second >= $DC00) and (Second <= $DFFF));
    if IsLowSurrogate then
    begin
      UnitsConsumed := 2;
      Exit(((First - $D800) shl 10) + (Second - $DC00) + $10000);
    end;
  end;
  UnitsConsumed := 1;
  Result := First;
end;

end.
