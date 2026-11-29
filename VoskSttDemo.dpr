program VoskSttDemo;

{==============================================================================*
 *  Vosk4Delphi - VoskSttDemo
 *------------------------------------------------------------------------------
 *  Minimal VCL sample project that demonstrates the Yutani.Audio.Vosk unit.
 *
 *  It shows how to:
 *   - pick an unpacked Vosk model from the .\vosk\ folder next to the EXE
 *   - enumerate Windows waveform-input (capture) devices via Winapi.MMSystem
 *   - capture 16 kHz / 16-bit / mono PCM with a small ping-pong buffer pool
 *     (pure MMSystem calls, no third-party audio library needed)
 *   - feed every captured chunk straight into TYutaniVoskSTT.FeedPCM16
 *   - marshal OnPartialResult / OnFinalResult into the VCL main thread
 *     with TThread.Queue
 *
 *  Build: Delphi 10.4+ (developed against Delphi 12/13), Win32 or Win64.
 *  Put libvosk.dll (plus its MinGW runtime DLLs) either next to the EXE or
 *  into the .\vosk\ subfolder - the wrapper searches both locations.
 *==============================================================================}

uses
  Vcl.Forms,
  uMain in 'uMain.pas' {FrmVoskDemo};

{$R *.res}

begin
  ReportMemoryLeaksOnShutdown := True;
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Vosk4Delphi Speech-to-Text Demo';
  Application.CreateForm(TFrmVoskDemo, FrmVoskDemo);
  Application.Run;
end.
