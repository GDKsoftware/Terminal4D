unit Terminal4D.Core.CharWidth.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTermCharWidthTests = class
  public
    [Test]
    [TestCase('Ascii', '65,1')]
    [TestCase('Space', '32,1')]
    [TestCase('Latin1', '233,1')]
    [TestCase('Control', '7,0')]
    [TestCase('CombiningAcute', '769,0')]
    [TestCase('ZeroWidthSpace', '8203,0')]
    [TestCase('CjkHan', '19990,2')]
    [TestCase('Hiragana', '12354,2')]
    [TestCase('HangulSyllable', '44032,2')]
    [TestCase('FullwidthA', '65313,2')]
    [TestCase('EmojiGrinning', '128512,2')]
    procedure Measure_Codepoint_ReturnsExpectedWidth(const Codepoint: Integer; const Expected: Integer);

    [Test]
    procedure CodepointAt_SurrogatePair_ReturnsAstralCodepointAndConsumesTwoUnits;

    [Test]
    procedure CodepointAt_BasicChar_ReturnsCodepointAndConsumesOneUnit;
  end;

implementation

uses
  Terminal4D.Core.CharWidth;

procedure TTermCharWidthTests.Measure_Codepoint_ReturnsExpectedWidth(const Codepoint: Integer; const Expected: Integer);
begin
  Assert.AreEqual(Expected, TTermCharWidth.Measure(Codepoint));
end;

procedure TTermCharWidthTests.CodepointAt_SurrogatePair_ReturnsAstralCodepointAndConsumesTwoUnits;
begin
  const Emoji = #$D83D#$DE00;
  var Consumed := 0;

  var Codepoint := TTermCharWidth.CodepointAt(Emoji, 1, Consumed);

  Assert.AreEqual($1F600, Codepoint);
  Assert.AreEqual(2, Consumed);
end;

procedure TTermCharWidthTests.CodepointAt_BasicChar_ReturnsCodepointAndConsumesOneUnit;
begin
  var Consumed := 0;

  var Codepoint := TTermCharWidth.CodepointAt('A', 1, Consumed);

  Assert.AreEqual(65, Codepoint);
  Assert.AreEqual(1, Consumed);
end;

end.
