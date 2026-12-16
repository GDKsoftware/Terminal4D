unit Terminal4D.Core.Environment;

interface

uses
  System.SysUtils,
  System.Classes;

type
  // Builds the environment of a child process from the variables of the
  // current process and a list of NAME=VALUE overrides. An override replaces
  // the variable of the same name (case-insensitive, as Windows compares
  // them), adds a new one, or removes it when its value is empty.
  TTermEnvironment = class
  private
    class function ReadName(const Variable: string): string; static;
    class function IsOverridden(const Variable: string; const Overrides: TStrings): Boolean; static;

  public
    class function Merge(const Variables: TArray<string>; const Overrides: TStrings): TArray<string>; static;
    class function ToBlock(const Variables: TArray<string>): string; static;
  end;

implementation

const
  NameValueSeparator = '=';
  // Windows keeps per-drive folders in variables such as "=C:=C:\Work": the
  // name starts with the separator, so the search for it starts one further.
  NameSearchStart = 1;
  Terminator = #0;

{ TTermEnvironment }

class function TTermEnvironment.Merge(const Variables: TArray<string>; const Overrides: TStrings): TArray<string>;
begin
  Result := [];
  for var Variable in Variables do
  begin
    if not IsOverridden(Variable, Overrides) then
      Result := Result + [Variable];
  end;

  for var Index := 0 to Overrides.Count - 1 do
  begin
    const Name = Overrides.Names[Index];
    const Value = Overrides.ValueFromIndex[Index];
    const IsKept = (not Name.IsEmpty) and (not Value.IsEmpty);
    if IsKept then
      Result := Result + [Format('%s%s%s', [Name, NameValueSeparator, Value])];
  end;
end;

class function TTermEnvironment.IsOverridden(const Variable: string; const Overrides: TStrings): Boolean;
begin
  const Name = ReadName(Variable);
  for var Index := 0 to Overrides.Count - 1 do
  begin
    const IsSameName = SameText(Overrides.Names[Index], Name);
    if IsSameName then
      Exit(True);
  end;

  Result := False;
end;

class function TTermEnvironment.ReadName(const Variable: string): string;
begin
  const SeparatorPosition = Variable.IndexOf(NameValueSeparator, NameSearchStart);
  const HasSeparator = (SeparatorPosition > 0);
  if HasSeparator then
    Result := Variable.Substring(0, SeparatorPosition)
  else
    Result := Variable;
end;

class function TTermEnvironment.ToBlock(const Variables: TArray<string>): string;
begin
  const Builder = TStringBuilder.Create;
  try
    for var Variable in Variables do
    begin
      Builder.Append(Variable);
      Builder.Append(Terminator);
    end;

    // An empty block still needs two terminators: one for the missing first
    // string and one that ends the block.
    const IsEmpty = (Length(Variables) = 0);
    if IsEmpty then
      Builder.Append(Terminator);

    Builder.Append(Terminator);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

end.
