unit Terminal4D.Vcl.Palette.Tests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTermPaletteTests = class
  public
    [Test]
    procedure ResolveForeground_Default_ReturnsLightGray;

    [Test]
    procedure ResolveBackground_Default_ReturnsNearBlack;

    [Test]
    procedure ResolveForeground_StandardRed_ReturnsTableColor;

    [Test]
    procedure ResolveForeground_TrueColor_ReturnsPackedRgb;

    [Test]
    procedure ResolveForeground_CubeBlack_ReturnsZero;

    [Test]
    procedure ResolveForeground_CubeWhite_ReturnsFullRgb;

    [Test]
    procedure ResolveForeground_Grayscale_ReturnsGrayLevel;

    [Test]
    procedure UseDefaults_DefaultColors_ReturnTheGivenColors;

    [Test]
    procedure UseDefaults_IndexedColor_StillComesFromTheScheme;

    [Test]
    procedure UseSchemeDefaults_AfterUseDefaults_RestoresTheSchemeColors;
  end;

implementation

uses
  Terminal4D.Core.Defines,
  Terminal4D.Vcl.Palette;

const
  OwnForeground = Cardinal($00333333);
  OwnBackground = Cardinal($00E4E7E9);

procedure TTermPaletteTests.ResolveForeground_Default_ReturnsLightGray;
begin
  Assert.AreEqual(Cardinal($00E0E0E0), TTermPalette.ResolveForeground(TTermColor.CreateDefault));
end;

procedure TTermPaletteTests.ResolveBackground_Default_ReturnsNearBlack;
begin
  Assert.AreEqual(Cardinal($000C0C0C), TTermPalette.ResolveBackground(TTermColor.CreateDefault));
end;

procedure TTermPaletteTests.ResolveForeground_StandardRed_ReturnsTableColor;
begin
  Assert.AreEqual(Cardinal($001F0FC5), TTermPalette.ResolveForeground(TTermColor.CreateIndexed(1)));
end;

procedure TTermPaletteTests.ResolveForeground_TrueColor_ReturnsPackedRgb;
begin
  var Expected := Cardinal(255 or (128 shl 8) or (0 shl 16));
  Assert.AreEqual(Expected, TTermPalette.ResolveForeground(TTermColor.CreateRGB(255, 128, 0)));
end;

procedure TTermPaletteTests.ResolveForeground_CubeBlack_ReturnsZero;
begin
  Assert.AreEqual(Cardinal(0), TTermPalette.ResolveForeground(TTermColor.CreateIndexed(16)));
end;

procedure TTermPaletteTests.ResolveForeground_CubeWhite_ReturnsFullRgb;
begin
  Assert.AreEqual(Cardinal($00FFFFFF), TTermPalette.ResolveForeground(TTermColor.CreateIndexed(231)));
end;

procedure TTermPaletteTests.ResolveForeground_Grayscale_ReturnsGrayLevel;
begin
  var Expected := Cardinal(8 or (8 shl 8) or (8 shl 16));
  Assert.AreEqual(Expected, TTermPalette.ResolveForeground(TTermColor.CreateIndexed(232)));
end;

procedure TTermPaletteTests.UseDefaults_DefaultColors_ReturnTheGivenColors;
begin
  TTermPalette.UseDefaults(OwnForeground, OwnBackground);
  try
    Assert.AreEqual(OwnForeground, TTermPalette.ResolveForeground(TTermColor.CreateDefault));
    Assert.AreEqual(OwnBackground, TTermPalette.ResolveBackground(TTermColor.CreateDefault));
  finally
    TTermPalette.UseSchemeDefaults;
  end;
end;

procedure TTermPaletteTests.UseDefaults_IndexedColor_StillComesFromTheScheme;
begin
  TTermPalette.UseDefaults(OwnForeground, OwnBackground);
  try
    Assert.AreEqual(Cardinal($001F0FC5), TTermPalette.ResolveForeground(TTermColor.CreateIndexed(1)));
    Assert.AreEqual(Cardinal($000C0C0C), TTermPalette.ResolveBackground(TTermColor.CreateIndexed(0)));
  finally
    TTermPalette.UseSchemeDefaults;
  end;
end;

procedure TTermPaletteTests.UseSchemeDefaults_AfterUseDefaults_RestoresTheSchemeColors;
begin
  TTermPalette.UseDefaults(OwnForeground, OwnBackground);
  TTermPalette.UseSchemeDefaults;

  Assert.AreEqual(Cardinal($00E0E0E0), TTermPalette.ResolveForeground(TTermColor.CreateDefault));
  Assert.AreEqual(Cardinal($000C0C0C), TTermPalette.ResolveBackground(TTermColor.CreateDefault));
end;

end.
