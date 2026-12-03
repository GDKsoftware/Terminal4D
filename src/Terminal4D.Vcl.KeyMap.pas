unit Terminal4D.Vcl.KeyMap;

interface

uses
  System.Classes;

type
  // Translates Windows virtual-key events into the VT input sequences a
  // terminal application expects. Returns an empty string when the key
  // carries no special meaning and should be handled as a typed character.
  TTermKeyMap = record
  private const
    Esc = #27;
  private
    class function ControlKey(const VirtualKey: Word): string; static;
    class function NavigationKey(const VirtualKey: Word): string; static;
    class function ModifiedNavigationKey(const VirtualKey: Word; const Modifier: Integer): string; static;
    class function MetaKey(const VirtualKey: Word; const ShiftPressed: Boolean): string; static;
    class function FunctionKey(const VirtualKey: Word): string; static;
    class function EncodeModifier(const HasShift, HasMeta, HasCtrl: Boolean): Integer; static;
  public
    class function TranslateKeyDown(const VirtualKey: Word; const Shift: TShiftState): string; static;
    class function PreparePaste(const Text: string; const Bracketed: Boolean): string; static;
  end;

implementation

uses
  System.SysUtils,
  Winapi.Windows;

class function TTermKeyMap.TranslateKeyDown(const VirtualKey: Word; const Shift: TShiftState): string;
begin
  var HasCtrl := (ssCtrl in Shift);
  var HasAlt := (ssAlt in Shift);
  var HasShift := (ssShift in Shift);
  // AltGr arrives as Ctrl+Alt and must keep producing regular characters.
  var HasMeta := (HasAlt and not HasCtrl);

  var IsBackTab := ((VirtualKey = VK_TAB) and HasShift);
  if IsBackTab then
    Exit(Esc + '[Z');

  // Shift+Enter and Alt+Enter insert a newline in readline-style prompts
  // (meta-enter) instead of submitting.
  var IsPromptNewline := ((VirtualKey = VK_RETURN) and (HasShift or HasMeta));
  if IsPromptNewline then
    Exit(Esc + #13);

  // Ctrl+Backspace erases the previous word (Ctrl+W in readline terms).
  var IsWordErase := ((VirtualKey = VK_BACK) and HasCtrl and not HasAlt);
  if IsWordErase then
    Exit(#23);

  var Modifier := EncodeModifier(HasShift, HasMeta, HasCtrl);
  if Modifier > 1 then
  begin
    var Sequence := ModifiedNavigationKey(VirtualKey, Modifier);
    if Sequence <> '' then
      Exit(Sequence);
  end;

  if HasMeta then
  begin
    var Meta := MetaKey(VirtualKey, HasShift);
    if Meta <> '' then
      Exit(Meta);
  end;

  var IsControlOnly := (HasCtrl and not HasAlt);
  if IsControlOnly then
  begin
    var Sequence := ControlKey(VirtualKey);
    if Sequence <> '' then
      Exit(Sequence);
  end;

  var Navigation := NavigationKey(VirtualKey);
  if Navigation <> '' then
    Exit(Navigation);

  Result := FunctionKey(VirtualKey);
end;

class function TTermKeyMap.PreparePaste(const Text: string; const Bracketed: Boolean): string;
begin
  const WithCarriageReturns = Text.Replace(#13#10, #13);
  const Normalized = WithCarriageReturns.Replace(#10, #13);
  if not Bracketed then
    Exit(Normalized);

  const WithoutEscapes = Normalized.Replace(Esc, '');
  Result := Format('%s[200~%s%s[201~', [Esc, WithoutEscapes, Esc]);
end;

class function TTermKeyMap.EncodeModifier(const HasShift, HasMeta, HasCtrl: Boolean): Integer;
begin
  Result := 1;
  if HasShift then
    Inc(Result, 1);
  if HasMeta then
    Inc(Result, 2);
  if HasCtrl then
    Inc(Result, 4);
end;

class function TTermKeyMap.ModifiedNavigationKey(const VirtualKey: Word; const Modifier: Integer): string;
begin
  var Suffix := '';
  case VirtualKey of
    VK_UP: Suffix := 'A';
    VK_DOWN: Suffix := 'B';
    VK_RIGHT: Suffix := 'C';
    VK_LEFT: Suffix := 'D';
    VK_HOME: Suffix := 'H';
    VK_END: Suffix := 'F';
  end;

  if Suffix <> '' then
    Exit(Format('%s[1;%d%s', [Esc, Modifier, Suffix]));

  case VirtualKey of
    VK_DELETE: Result := Format('%s[3;%d~', [Esc, Modifier]);
    VK_PRIOR: Result := Format('%s[5;%d~', [Esc, Modifier]);
    VK_NEXT: Result := Format('%s[6;%d~', [Esc, Modifier]);
  else
    Result := '';
  end;
end;

class function TTermKeyMap.MetaKey(const VirtualKey: Word; const ShiftPressed: Boolean): string;
begin
  var IsLetter := ((VirtualKey >= Ord('A')) and (VirtualKey <= Ord('Z')));
  if IsLetter then
  begin
    var Letter := Chr(VirtualKey);
    if not ShiftPressed then
      Letter := Chr(Ord(Letter) + 32);
    Exit(Esc + Letter);
  end;

  if VirtualKey = VK_BACK then
    Exit(Esc + #127);

  Result := '';
end;

class function TTermKeyMap.ControlKey(const VirtualKey: Word): string;
begin
  var IsLetter := ((VirtualKey >= Ord('A')) and (VirtualKey <= Ord('Z')));
  if IsLetter then
    Exit(Chr(VirtualKey - Ord('A') + 1));

  case VirtualKey of
    VK_OEM_4: Result := #27;  // Ctrl+[
    VK_OEM_6: Result := #29;  // Ctrl+]
    VK_OEM_5: Result := #28;  // Ctrl+backslash
    VK_OEM_MINUS: Result := #31;  // Ctrl+- (undo in readline-style prompts)
    VK_SPACE: Result := #0;
  else
    Result := '';
  end;
end;

class function TTermKeyMap.NavigationKey(const VirtualKey: Word): string;
begin
  case VirtualKey of
    VK_UP: Result := Esc + '[A';
    VK_DOWN: Result := Esc + '[B';
    VK_RIGHT: Result := Esc + '[C';
    VK_LEFT: Result := Esc + '[D';
    VK_HOME: Result := Esc + '[H';
    VK_END: Result := Esc + '[F';
    VK_INSERT: Result := Esc + '[2~';
    VK_DELETE: Result := Esc + '[3~';
    VK_PRIOR: Result := Esc + '[5~';
    VK_NEXT: Result := Esc + '[6~';
    VK_RETURN: Result := #13;
    VK_BACK: Result := #127;
    VK_TAB: Result := #9;
    VK_ESCAPE: Result := #27;
  else
    Result := '';
  end;
end;

class function TTermKeyMap.FunctionKey(const VirtualKey: Word): string;
begin
  case VirtualKey of
    VK_F1: Result := Esc + 'OP';
    VK_F2: Result := Esc + 'OQ';
    VK_F3: Result := Esc + 'OR';
    VK_F4: Result := Esc + 'OS';
    VK_F5: Result := Esc + '[15~';
    VK_F6: Result := Esc + '[17~';
    VK_F7: Result := Esc + '[18~';
    VK_F8: Result := Esc + '[19~';
    VK_F9: Result := Esc + '[20~';
    VK_F10: Result := Esc + '[21~';
    VK_F11: Result := Esc + '[23~';
    VK_F12: Result := Esc + '[24~';
  else
    Result := '';
  end;
end;

end.
