unit Terminal4D.Core.Utf8Decoder;

interface

uses
  System.SysUtils;

type
  // Incremental UTF-8 decoder that tolerates byte chunks which split a
  // multi-byte sequence across boundaries (as happens when reading a pipe).
  TTermUtf8Decoder = class
  private
    FPending: TBytes;

    function CompleteLength(const Data: TBytes): Integer;
    function SequenceLength(const LeadByte: Byte): Integer;
  public
    function Feed(const Data: TBytes): string;
    procedure Reset;
  end;

implementation

function TTermUtf8Decoder.Feed(const Data: TBytes): string;
begin
  var Combined := FPending + Data;
  var Complete := CompleteLength(Combined);

  var Decodable: TBytes;
  SetLength(Decodable, Complete);
  if Complete > 0 then
    Move(Combined[0], Decodable[0], Complete);

  var Remaining := Length(Combined) - Complete;
  SetLength(FPending, Remaining);
  if Remaining > 0 then
    Move(Combined[Complete], FPending[0], Remaining);

  Result := TEncoding.UTF8.GetString(Decodable);
end;

function TTermUtf8Decoder.CompleteLength(const Data: TBytes): Integer;
begin
  var Index := 0;
  var Total := Length(Data);
  while Index < Total do
  begin
    var Needed := SequenceLength(Data[Index]);
    var HasFullSequence := (Index + Needed <= Total);
    if not HasFullSequence then
      Break;
    Inc(Index, Needed);
  end;
  Result := Index;
end;

function TTermUtf8Decoder.SequenceLength(const LeadByte: Byte): Integer;
begin
  if (LeadByte and $80) = $00 then
    Result := 1
  else if (LeadByte and $E0) = $C0 then
    Result := 2
  else if (LeadByte and $F0) = $E0 then
    Result := 3
  else if (LeadByte and $F8) = $F0 then
    Result := 4
  else
    Result := 1;
end;

procedure TTermUtf8Decoder.Reset;
begin
  SetLength(FPending, 0);
end;

end.
