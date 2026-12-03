unit Terminal4D.Demo.MainForm;

interface

uses
  System.Classes,
  System.SysUtils,
  Vcl.Forms,
  Vcl.Controls,
  Terminal4D.Vcl.TerminalControl;

type
  TDemoForm = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormShow(Sender: TObject);
  private
    FTerminal: TTerminal4DControl;

    function CommandToRun: string;
    procedure TerminalTerminated(Sender: TObject);
  end;

var
  DemoForm: TDemoForm;

implementation

{$R *.dfm}

procedure TDemoForm.FormCreate(Sender: TObject);
begin
  FTerminal := TTerminal4DControl.Create(Self);
  FTerminal.Parent := Self;
  FTerminal.Align := alClient;
  FTerminal.OnTerminated := TerminalTerminated;
end;

procedure TDemoForm.FormShow(Sender: TObject);
begin
  FTerminal.SetFocus;
  FTerminal.Start(CommandToRun);
  Caption := Format('Terminal4D Demo - %s', [CommandToRun]);
end;

procedure TDemoForm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  FTerminal.Stop;
end;

function TDemoForm.CommandToRun: string;
begin
  if ParamCount >= 1 then
    Result := ParamStr(1)
  else
    Result := 'powershell.exe';
end;

procedure TDemoForm.TerminalTerminated(Sender: TObject);
begin
  Caption := Format('Terminal4D Demo - %s (exited)', [CommandToRun]);
end;

end.
