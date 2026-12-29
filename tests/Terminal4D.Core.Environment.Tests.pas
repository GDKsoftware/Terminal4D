unit Terminal4D.Core.Environment.Tests;

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTermEnvironmentTests = class
  private
    FOverrides: TStringList;

  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Merge_WithoutOverrides_KeepsVariablesInOrder;

    [Test]
    procedure Merge_OverrideWithOtherCase_ReplacesVariable;

    [Test]
    procedure Merge_NewName_AppendsVariable;

    [Test]
    procedure Merge_EmptyValue_RemovesVariable;

    [Test]
    procedure Merge_DriveFolderVariable_IsKept;

    [Test]
    procedure ToBlock_Variables_EndsEachWithNullAndBlockWithSecondNull;

    [Test]
    procedure ToBlock_NoVariables_ReturnsTwoNulls;
  end;

implementation

uses
  Terminal4D.Core.Environment;

{ TTermEnvironmentTests }

procedure TTermEnvironmentTests.Setup;
begin
  FOverrides := TStringList.Create;
end;

procedure TTermEnvironmentTests.TearDown;
begin
  FOverrides.Free;
end;

procedure TTermEnvironmentTests.Merge_WithoutOverrides_KeepsVariablesInOrder;
begin
  const Merged = TTermEnvironment.Merge(['B=2', 'A=1'], FOverrides);

  Assert.AreEqual<NativeInt>(2, Length(Merged));
  Assert.AreEqual('B=2', Merged[0]);
  Assert.AreEqual('A=1', Merged[1]);
end;

procedure TTermEnvironmentTests.Merge_OverrideWithOtherCase_ReplacesVariable;
begin
  FOverrides.Add('PATH=C:\Tools');

  const Merged = TTermEnvironment.Merge(['Path=C:\Windows', 'TEMP=C:\Temp'], FOverrides);

  Assert.AreEqual<NativeInt>(2, Length(Merged));
  Assert.AreEqual('TEMP=C:\Temp', Merged[0]);
  Assert.AreEqual('PATH=C:\Tools', Merged[1]);
end;

procedure TTermEnvironmentTests.Merge_NewName_AppendsVariable;
begin
  FOverrides.Add('CONFIG_DIR=C:\Config');

  const Merged = TTermEnvironment.Merge(['TEMP=C:\Temp'], FOverrides);

  Assert.AreEqual<NativeInt>(2, Length(Merged));
  Assert.AreEqual('CONFIG_DIR=C:\Config', Merged[1]);
end;

procedure TTermEnvironmentTests.Merge_EmptyValue_RemovesVariable;
begin
  FOverrides.Add('SECRET=');

  const Merged = TTermEnvironment.Merge(['SECRET=1', 'TEMP=C:\Temp'], FOverrides);

  Assert.AreEqual<NativeInt>(1, Length(Merged));
  Assert.AreEqual('TEMP=C:\Temp', Merged[0]);
end;

procedure TTermEnvironmentTests.Merge_DriveFolderVariable_IsKept;
begin
  FOverrides.Add('C:=D:\Other');

  const Merged = TTermEnvironment.Merge(['=C:=C:\Work'], FOverrides);

  Assert.AreEqual('=C:=C:\Work', Merged[0]);
end;

procedure TTermEnvironmentTests.ToBlock_Variables_EndsEachWithNullAndBlockWithSecondNull;
begin
  const Block = TTermEnvironment.ToBlock(['A=1', 'B=2']);

  Assert.AreEqual('A=1'#0'B=2'#0#0, Block);
end;

procedure TTermEnvironmentTests.ToBlock_NoVariables_ReturnsTwoNulls;
begin
  const Block = TTermEnvironment.ToBlock([]);

  Assert.AreEqual(#0#0, Block);
end;

end.
