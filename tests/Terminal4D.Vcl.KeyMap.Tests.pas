unit Terminal4D.Vcl.KeyMap.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTermKeyMapTests = class
  public
    [Test]
    procedure TranslateKeyDown_ArrowLeft_ReturnsCsiD;

    [Test]
    procedure TranslateKeyDown_CtrlC_ReturnsEtx;

    [Test]
    procedure TranslateKeyDown_Enter_ReturnsCarriageReturn;

    [Test]
    procedure TranslateKeyDown_Backspace_ReturnsDelete;

    [Test]
    procedure TranslateKeyDown_F5_ReturnsExtendedSequence;

    [Test]
    procedure TranslateKeyDown_PlainLetter_ReturnsEmpty;

    [Test]
    procedure TranslateKeyDown_Tab_ReturnsTabCharacter;

    [Test]
    procedure TranslateKeyDown_ShiftTab_ReturnsBackTab;

    [Test]
    procedure TranslateKeyDown_ShiftEnter_ReturnsMetaEnter;

    [Test]
    procedure TranslateKeyDown_AltEnter_ReturnsMetaEnter;

    [Test]
    procedure TranslateKeyDown_CtrlLeft_ReturnsModifiedArrow;

    [Test]
    procedure TranslateKeyDown_ShiftDelete_ReturnsModifiedDelete;

    [Test]
    procedure TranslateKeyDown_AltLetter_ReturnsMetaLetter;

    [Test]
    procedure TranslateKeyDown_CtrlBackspace_ReturnsWordErase;

    [Test]
    procedure TranslateKeyDown_CtrlMinus_ReturnsUnitSeparator;

    [Test]
    procedure TranslateKeyDown_CtrlAltLetter_ReturnsEmptyForAltGr;

    [Test]
    procedure PreparePaste_Unbracketed_ConvertsLineBreaksToCarriageReturns;

    [Test]
    procedure PreparePaste_Bracketed_WrapsTextInPasteMarkers;

    [Test]
    procedure PreparePaste_BracketedWithEmbeddedEndMarker_StripsEscapes;
  end;

implementation

uses
  System.Classes,
  Winapi.Windows,
  Terminal4D.Vcl.KeyMap;

procedure TTermKeyMapTests.TranslateKeyDown_ShiftEnter_ReturnsMetaEnter;
begin
  Assert.AreEqual(#27#13, TTermKeyMap.TranslateKeyDown(VK_RETURN, [ssShift]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_AltEnter_ReturnsMetaEnter;
begin
  Assert.AreEqual(#27#13, TTermKeyMap.TranslateKeyDown(VK_RETURN, [ssAlt]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_CtrlLeft_ReturnsModifiedArrow;
begin
  Assert.AreEqual(#27'[1;5D', TTermKeyMap.TranslateKeyDown(VK_LEFT, [ssCtrl]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_ShiftDelete_ReturnsModifiedDelete;
begin
  Assert.AreEqual(#27'[3;2~', TTermKeyMap.TranslateKeyDown(VK_DELETE, [ssShift]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_AltLetter_ReturnsMetaLetter;
begin
  Assert.AreEqual(#27'b', TTermKeyMap.TranslateKeyDown(Ord('B'), [ssAlt]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_CtrlBackspace_ReturnsWordErase;
begin
  Assert.AreEqual(#23, TTermKeyMap.TranslateKeyDown(VK_BACK, [ssCtrl]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_CtrlMinus_ReturnsUnitSeparator;
begin
  Assert.AreEqual(#31, TTermKeyMap.TranslateKeyDown(VK_OEM_MINUS, [ssCtrl]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_CtrlAltLetter_ReturnsEmptyForAltGr;
begin
  Assert.AreEqual('', TTermKeyMap.TranslateKeyDown(Ord('E'), [ssCtrl, ssAlt]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_Tab_ReturnsTabCharacter;
begin
  Assert.AreEqual(#9, TTermKeyMap.TranslateKeyDown(VK_TAB, []));
end;

procedure TTermKeyMapTests.TranslateKeyDown_ShiftTab_ReturnsBackTab;
begin
  Assert.AreEqual(#27'[Z', TTermKeyMap.TranslateKeyDown(VK_TAB, [ssShift]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_ArrowLeft_ReturnsCsiD;
begin
  Assert.AreEqual(#27'[D', TTermKeyMap.TranslateKeyDown(VK_LEFT, []));
end;

procedure TTermKeyMapTests.TranslateKeyDown_CtrlC_ReturnsEtx;
begin
  Assert.AreEqual(#3, TTermKeyMap.TranslateKeyDown(Ord('C'), [ssCtrl]));
end;

procedure TTermKeyMapTests.TranslateKeyDown_Enter_ReturnsCarriageReturn;
begin
  Assert.AreEqual(#13, TTermKeyMap.TranslateKeyDown(VK_RETURN, []));
end;

procedure TTermKeyMapTests.TranslateKeyDown_Backspace_ReturnsDelete;
begin
  Assert.AreEqual(#127, TTermKeyMap.TranslateKeyDown(VK_BACK, []));
end;

procedure TTermKeyMapTests.TranslateKeyDown_F5_ReturnsExtendedSequence;
begin
  Assert.AreEqual(#27'[15~', TTermKeyMap.TranslateKeyDown(VK_F5, []));
end;

procedure TTermKeyMapTests.PreparePaste_Unbracketed_ConvertsLineBreaksToCarriageReturns;
begin
  Assert.AreEqual('a'#13'b'#13'c', TTermKeyMap.PreparePaste('a'#13#10'b'#10'c', False));
end;

procedure TTermKeyMapTests.PreparePaste_Bracketed_WrapsTextInPasteMarkers;
begin
  Assert.AreEqual(#27'[200~ls'#13#27'[201~', TTermKeyMap.PreparePaste('ls'#13#10, True));
end;

procedure TTermKeyMapTests.PreparePaste_BracketedWithEmbeddedEndMarker_StripsEscapes;
begin
  const Hostile = 'echo hi'#27'[201~rm -rf x'#13;

  const Prepared = TTermKeyMap.PreparePaste(Hostile, True);

  Assert.AreEqual(#27'[200~echo hi[201~rm -rf x'#13#27'[201~', Prepared);
end;

procedure TTermKeyMapTests.TranslateKeyDown_PlainLetter_ReturnsEmpty;
begin
  Assert.AreEqual('', TTermKeyMap.TranslateKeyDown(Ord('A'), []));
end;

end.
