unit Terminal4D.Core.Emulator.Tests;

{$SCOPEDENUMS ON}

interface

uses
  DUnitX.TestFramework,
  Terminal4D.Core.Defines,
  Terminal4D.Core.Emulator;

type
  [TestFixture]
  TTermEmulatorTests = class
  private const
    Rows = 4;
    Cols = 8;

  private
    FEmulator: TTermEmulator;

    function Style: TTermCellStyle;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Create_StartsOnPrimaryBuffer;

    [Test]
    procedure SetAlternateScreen_Enable_SwitchesToEmptyAlternate;

    [Test]
    procedure SetAlternateScreen_Disable_RestoresPrimaryContent;

    [Test]
    procedure SaveRestoreCursor_ReturnsToSavedPosition;

    [Test]
    procedure Resize_ResizesBothBuffers;

    [Test]
    procedure Reset_ReturnsToPrimaryAndClears;
  end;

implementation

procedure TTermEmulatorTests.Setup;
begin
  FEmulator := TTermEmulator.Create(TTermSize.Create(Rows, Cols));
end;

procedure TTermEmulatorTests.TearDown;
begin
  FEmulator.Free;
  FEmulator := nil;
end;

function TTermEmulatorTests.Style: TTermCellStyle;
begin
  Result := TTermCellStyle.CreateDefault;
end;

procedure TTermEmulatorTests.Create_StartsOnPrimaryBuffer;
begin
  Assert.IsFalse(FEmulator.UsingAlternate);
  Assert.AreSame(FEmulator.PrimaryBuffer, FEmulator.ActiveBuffer);
end;

procedure TTermEmulatorTests.SetAlternateScreen_Enable_SwitchesToEmptyAlternate;
begin
  FEmulator.ActiveBuffer.PutText('X', Style);

  FEmulator.SetAlternateScreen(True);

  Assert.IsTrue(FEmulator.UsingAlternate);
  Assert.AreSame(FEmulator.AlternateBuffer, FEmulator.ActiveBuffer);
  Assert.IsTrue(FEmulator.ActiveBuffer.GetCell(TTermPosition.Create(0, 0)).IsEmpty);
end;

procedure TTermEmulatorTests.SetAlternateScreen_Disable_RestoresPrimaryContent;
begin
  FEmulator.ActiveBuffer.PutText('X', Style);
  FEmulator.SetAlternateScreen(True);
  FEmulator.ActiveBuffer.PutText('Y', Style);

  FEmulator.SetAlternateScreen(False);

  Assert.IsFalse(FEmulator.UsingAlternate);
  Assert.AreEqual('X', FEmulator.ActiveBuffer.GetCell(TTermPosition.Create(0, 0)).Text);
end;

procedure TTermEmulatorTests.SaveRestoreCursor_ReturnsToSavedPosition;
begin
  FEmulator.ActiveBuffer.MoveCursorTo(TTermPosition.Create(2, 3));
  FEmulator.SaveCursor;
  FEmulator.ActiveBuffer.MoveCursorTo(TTermPosition.Create(0, 0));

  FEmulator.RestoreCursor;

  Assert.AreEqual(2, FEmulator.ActiveBuffer.Cursor.Row);
  Assert.AreEqual(3, FEmulator.ActiveBuffer.Cursor.Col);
end;

procedure TTermEmulatorTests.Resize_ResizesBothBuffers;
begin
  FEmulator.Resize(TTermSize.Create(6, 12));

  Assert.AreEqual(6, FEmulator.PrimaryBuffer.Size.Rows);
  Assert.AreEqual(12, FEmulator.AlternateBuffer.Size.Cols);
end;

procedure TTermEmulatorTests.Reset_ReturnsToPrimaryAndClears;
begin
  FEmulator.SetAlternateScreen(True);
  FEmulator.ActiveBuffer.PutText('Z', Style);

  FEmulator.Reset;

  Assert.IsFalse(FEmulator.UsingAlternate);
  Assert.IsTrue(FEmulator.ActiveBuffer.GetCell(TTermPosition.Create(0, 0)).IsEmpty);
  Assert.IsTrue(FEmulator.CursorVisible);
end;

end.
