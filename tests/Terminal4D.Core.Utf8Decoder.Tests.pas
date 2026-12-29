unit Terminal4D.Core.Utf8Decoder.Tests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTermUtf8DecoderTests = class
  private
    function Bytes(const Values: array of Byte): TBytes;
  public
    [Test]
    procedure Feed_Ascii_ReturnsText;

    [Test]
    procedure Feed_TwoByteSequenceSplit_ReassemblesAcrossFeeds;

    [Test]
    procedure Feed_FourByteEmojiSplit_ReassemblesAcrossFeeds;

    [Test]
    procedure Feed_IncompleteTail_HoldsUntilCompleted;

    [Test]
    procedure Feed_InvalidByte_DecodesToReplacementCharacter;

    [Test]
    procedure Feed_LeadByteWithoutContinuation_KeepsTheTextAfterIt;

    [Test]
    procedure Feed_ValidSequenceAfterInvalidByte_DecodesTheSequence;
  end;

implementation

uses
  Terminal4D.Core.Utf8Decoder;

function TTermUtf8DecoderTests.Bytes(const Values: array of Byte): TBytes;
begin
  SetLength(Result, Length(Values));
  for var Index := 0 to High(Values) do
    Result[Index] := Values[Index];
end;

procedure TTermUtf8DecoderTests.Feed_Ascii_ReturnsText;
begin
  var Decoder := TTermUtf8Decoder.Create;
  try
    Assert.AreEqual('Hi', Decoder.Feed(Bytes([Ord('H'), Ord('i')])));
  finally
    Decoder.Free;
  end;
end;

procedure TTermUtf8DecoderTests.Feed_TwoByteSequenceSplit_ReassemblesAcrossFeeds;
begin
  var Decoder := TTermUtf8Decoder.Create;
  try
    Assert.AreEqual('', Decoder.Feed(Bytes([$C3])), 'Lead byte alone yields nothing');
    Assert.AreEqual(#$00E9, Decoder.Feed(Bytes([$A9])), 'Continuation completes the code point');
  finally
    Decoder.Free;
  end;
end;

procedure TTermUtf8DecoderTests.Feed_FourByteEmojiSplit_ReassemblesAcrossFeeds;
begin
  var Decoder := TTermUtf8Decoder.Create;
  try
    var First := Decoder.Feed(Bytes([$F0, $9F]));
    var Second := Decoder.Feed(Bytes([$98, $80]));
    Assert.AreEqual('', First);
    Assert.AreEqual(#$D83D#$DE00, Second, 'Grinning face emoji reassembled');
  finally
    Decoder.Free;
  end;
end;

procedure TTermUtf8DecoderTests.Feed_IncompleteTail_HoldsUntilCompleted;
begin
  var Decoder := TTermUtf8Decoder.Create;
  try
    var Chunk := Decoder.Feed(Bytes([Ord('A'), $E2, $82]));
    Assert.AreEqual('A', Chunk, 'Only the complete ASCII byte is returned');
    Assert.AreEqual(#$20AC, Decoder.Feed(Bytes([$AC])), 'Euro sign completed by final byte');
  finally
    Decoder.Free;
  end;
end;

procedure TTermUtf8DecoderTests.Feed_InvalidByte_DecodesToReplacementCharacter;
begin
  const Decoder = TTermUtf8Decoder.Create;
  try
    const Text = Decoder.Feed(Bytes([Ord('A'), $FF, Ord('B')]));

    Assert.AreEqual('A'#$FFFD'B', Text);
  finally
    Decoder.Free;
  end;
end;

procedure TTermUtf8DecoderTests.Feed_LeadByteWithoutContinuation_KeepsTheTextAfterIt;
begin
  const Decoder = TTermUtf8Decoder.Create;
  try
    const Text = Decoder.Feed(Bytes([$C3, Ord('A'), Ord('B')]));

    Assert.AreEqual(#$FFFD'AB', Text);
  finally
    Decoder.Free;
  end;
end;

procedure TTermUtf8DecoderTests.Feed_ValidSequenceAfterInvalidByte_DecodesTheSequence;
begin
  const Decoder = TTermUtf8Decoder.Create;
  try
    Decoder.Feed(Bytes([$FF]));

    const Text = Decoder.Feed(Bytes([$C3, $A9]));

    Assert.AreEqual(#$00E9, Text);
  finally
    Decoder.Free;
  end;
end;

end.
