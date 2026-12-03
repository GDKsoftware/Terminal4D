unit Terminal4D.Core.SessionToken;

interface

type
  ITermSessionToken = interface
    ['{1CE35D33-C1BC-44D2-9B54-536DB82EAFF4}']
    function GetAlive: Boolean;
    procedure Revoke;

    property Alive: Boolean read GetAlive;
  end;

  TTermSessionToken = class(TInterfacedObject, ITermSessionToken)
  private
    FAlive: Boolean;

    function GetAlive: Boolean;

  public
    constructor Create;

    procedure Revoke;
  end;

implementation

constructor TTermSessionToken.Create;
begin
  inherited Create;
  FAlive := True;
end;

procedure TTermSessionToken.Revoke;
begin
  FAlive := False;
end;

function TTermSessionToken.GetAlive: Boolean;
begin
  Result := FAlive;
end;

end.
