program Terminal4DDemo;

uses
  Vcl.Forms,
  Terminal4D.Demo.MainForm in 'Terminal4D.Demo.MainForm.pas' {DemoForm};

begin
  Application.Initialize;
  Application.Title := 'Terminal4D Demo';
  Application.CreateForm(TDemoForm, DemoForm);
  Application.Run;
end.
