unit uMain;

{==============================================================================*
 *  uMain - main form of the VoskSttDemo sample project
 *------------------------------------------------------------------------------
 *  Author : Lara Miriam Tamy Reschke / LamitaOne
 *  Demonstrates the Yutani.Audio.Vosk wrapper using nothing but the built-in
 *  Windows multimedia API (Winapi.MMSystem) for microphone capture - no
 *  third-party audio library required.
 *
 *  What this form shows:
 *   - Model selection: automatic scan of .\vosk\ (next to the EXE) for
 *     unpacked Vosk model folders, plus a Browse button for custom paths.
 *   - Microphone selection: waveInGetNumDevs / waveInGetDevCaps enumeration
 *     plus the WAVE_MAPPER "system default" pseudo device.
 *   - Capture: 16000 Hz / 16-bit / mono PCM with 3 ping-pong buffers of
 *     100 ms (3200 bytes) each. Every filled buffer is passed to
 *     TYutaniVoskSTT.FeedPCM16 directly from the MMSystem callback thread.
 *   - The Vosk events fire on that callback thread, so all handlers marshal
 *     their UI updates into the VCL main thread with TThread.Queue.
 *   - Status display for the DLL (VoskLibraryAvailable / VoskLibraryStatus)
 *     and the recognizer (Active / LastError).
 *==============================================================================}

interface

uses
  Winapi.Windows, Winapi.MMSystem, Winapi.ShellAPI,
  System.SysUtils, System.Classes, System.Math,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Yutani.Audio.Vosk;

const
  // Audio format required by the Vosk recognizer: 16 kHz, 16-bit, mono PCM.
  SAMPLE_RATE = 16000;
  CHANNEL_COUNT = 1;
  BITS_PER_SAMPLE = 16;
  BYTES_PER_SAMPLE = BITS_PER_SAMPLE div 8;       // 2 bytes per sample frame
  BLOCK_ALIGN = CHANNEL_COUNT * BYTES_PER_SAMPLE; // 2

  // Ping-pong buffer pool: several short buffers that are re-queued in the
  // WIM_DATA callback, so capture never stalls while Vosk decodes a chunk.
  CAPTURE_BUFFER_COUNT = 3;                       // 3 buffers ...
  CAPTURE_BUFFER_MS = 100;                        // ... of 100 ms each
  CAPTURE_BUFFER_BYTES = SAMPLE_RATE * BLOCK_ALIGN * CAPTURE_BUFFER_MS
    div 1000;                                     // = 3200 bytes

type
  TFrmVoskDemo = class(TForm)
    grpModel: TGroupBox;
    lblModels: TLabel;
    cboModels: TComboBox;
    btnBrowse: TButton;
    btnDownloadModels: TButton;
    grpDevice: TGroupBox;
    lblDevice: TLabel;
    cboDevices: TComboBox;
    btnRefreshDevices: TButton;
    grpControl: TGroupBox;
    btnStart: TButton;
    btnStop: TButton;
    chkMute: TCheckBox;
    btnFlush: TButton;
    lblFormat: TLabel;
    lblPartialCap: TLabel;
    edtPartial: TEdit;
    lblFinalCap: TLabel;
    memFinal: TMemo;
    pnlStatus: TPanel;
    lblLibStatus: TLabel;
    lblVoskStatus: TLabel;
    lblCaptureStatus: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnBrowseClick(Sender: TObject);
    procedure btnDownloadModelsClick(Sender: TObject);
    procedure btnRefreshDevicesClick(Sender: TObject);
    procedure btnStartClick(Sender: TObject);
    procedure btnStopClick(Sender: TObject);
    procedure chkMuteClick(Sender: TObject);
    procedure btnFlushClick(Sender: TObject);
  private
    // The recognizer. Created on Start Listening with the selected model,
    // flushed and freed again on Stop. Nil while idle.
    FVosk: TYutaniVoskSTT;
    // Open waveform-input handle; 0 while idle.
    FWaveIn: HWAVEIN;
    // True between waveInStart and waveInReset. Read by the capture
    // callback thread; simple Boolean writes are atomic, and the lifetime
    // rules below make this race free (see StopCapture).
    FCapturing: Boolean;
  // Ping-pong pool: each WAVEHDR points at its own 3200-byte buffer.
  FHeaders: array [0..CAPTURE_BUFFER_COUNT - 1] of TWaveHdr;
  FBuffers: array [0..CAPTURE_BUFFER_COUNT - 1]
    of array [0..CAPTURE_BUFFER_BYTES - 1] of Byte;
    // Full model paths, parallel to cboModels.Items (the combo only shows
    // a display name; folders picked via Browse... may live anywhere).
    FModelPaths: TStringList;
    // Last folder chosen via Browse... - re-added on every ScanModels run
    // so a rescan does not lose the user's custom selection.
    FCustomModelDir: string;
    // Guards the callback-side access to FCapturing / FVosk / FWaveIn, so
    // StopCapture can never free the recognizer while the MMSystem driver
    // thread is still inside HandleWaveData. Recursive per thread, so the
    // WIM_DATA notifications that waveInReset fires synchronously on the
    // stopping thread cannot deadlock against it.
    FSection: TRTLCriticalSection;
    // Last error of a recognizer that was already freed again (kept so the
    // status line can explain why a session ended).
    FLastVoskError: string;

    function VoskRootFolder: string;
    function SelectedModelPath: string;
    function SelectedDeviceId: UINT;
    procedure ScanModels;
    procedure EnumInputDevices;
    procedure UpdateStatus;
    function StartCapture: Boolean;
    procedure StopCapture;
    // Called on the MMSystem callback thread for every filled buffer.
    procedure HandleWaveData(AHeader: PWaveHdr);
    // Vosk events - fire on the capture callback thread, marshal to VCL!
    procedure VoskPartialResult(Sender: TObject; const AText: string);
    procedure VoskFinalResult(Sender: TObject; const AText: string);
    procedure VoskError(Sender: TObject; const AMsg: string);
  end;

var
  FrmVoskDemo: TFrmVoskDemo;

implementation

{$R *.dfm}

{ Standalone helper (no Self involved): does this directory look like an
  unpacked Vosk model? Every model archive ships the small 'conf' file plus
  the 'am' (acoustic model) and 'graph' (decoding graph) folders. Matching
  only the folder name ('vosk-model-...') is not enough - users rename
  their folders, and a wrong directory would just make vosk_model_new fail. }
function IsVoskModel(const ADir: string): Boolean;
var
  P: string;
begin
  Result := DirectoryExists(ADir);
  if not Result then
    Exit;
  P := IncludeTrailingPathDelimiter(ADir);
  Result := FileExists(P + 'conf') or
    (DirectoryExists(P + 'am') and DirectoryExists(P + 'graph'));
end;

{ MMSystem invokes this procedure on its own driver thread whenever the
  device has filled a buffer (WIM_DATA message). dwInstance carries the
  form pointer we passed to waveInOpen, dwParam1 points at the completed
  WAVEHDR. Keep the work here minimal: no VCL access, no dialogs - the
  actual PCM handling happens in TFrmVoskDemo.HandleWaveData. }
procedure WaveInCallback(hwi: HWAVEIN; uMsg: UINT; dwInstance, dwParam1,
  dwParam2: DWORD_PTR); stdcall;
begin
  if (uMsg = WIM_DATA) and (dwInstance <> 0) then
    TFrmVoskDemo(TObject(dwInstance)).HandleWaveData(PWaveHdr(dwParam1));
end;

// =============================================================================
// Form lifecycle
// =============================================================================

procedure TFrmVoskDemo.FormCreate(Sender: TObject);
begin
  FVosk := nil;
  FWaveIn := 0;
  FCapturing := False;
  FCustomModelDir := '';
  FModelPaths := TStringList.Create;
  InitializeCriticalSection(FSection);

  ScanModels;        // fill the model combo from .\vosk\ (+ custom folder)
  EnumInputDevices;  // fill the microphone combo via waveInGetDevCaps

  UpdateStatus;
end;

procedure TFrmVoskDemo.FormDestroy(Sender: TObject);
begin
  // Stops the capture device, flushes pending speech and frees the
  // recognizer - safe to call even when nothing is running.
  StopCapture;
  FModelPaths.Free;
  DeleteCriticalSection(FSection);

  // Speech events still queued from the capture thread would touch
  // destroyed controls during shutdown - drop whatever never ran.
  TThread.RemoveQueuedEvents(nil);
end;

// =============================================================================
// Model discovery
// =============================================================================

function TFrmVoskDemo.VoskRootFolder: string;
begin
  // .\vosk next to the EXE - the same folder Yutani.Audio.Vosk searches
  // for libvosk.dll, so one folder holds the DLL and the models.
  Result := ExtractFilePath(ParamStr(0)) + 'vosk';
end;

procedure TFrmVoskDemo.ScanModels;
var
  Root: string;

  // Adds a model entry unless the same path is already listed. The combo
  // shows ADisplayName, FModelPaths keeps the full path at the same index.
  procedure AddModel(const ADisplayName, AFullPath: string);
  begin
    if FModelPaths.IndexOf(AFullPath) >= 0 then
      Exit;
    FModelPaths.Add(AFullPath);
    cboModels.Items.Add(ADisplayName);
  end;

var
  SR: TSearchRec;
begin
  cboModels.Items.BeginUpdate;
  try
    cboModels.Items.Clear;
    FModelPaths.Clear;
    Root := VoskRootFolder;

    // Case 1: the .\vosk folder itself is one unpacked model.
    if IsVoskModel(Root) then
      AddModel('vosk (the .\vosk folder itself)', Root);

    // Case 2: every direct subfolder of .\vosk is a model candidate.
    // This covers the usual layout .\vosk\vosk-model-small-en-us-0.15\...
    if DirectoryExists(Root) then
    begin
      if System.SysUtils.FindFirst(IncludeTrailingPathDelimiter(Root) + '*',
        faDirectory, SR) = 0 then
      try
        repeat
          // Skip '.', '..', and plain files (the faDirectory check).
          if (SR.Attr and faDirectory <> 0) and (SR.Name <> '.') and
            (SR.Name <> '..') and (SR.Name <> '') then
          begin
            if IsVoskModel(IncludeTrailingPathDelimiter(Root) + SR.Name) then
              AddModel(SR.Name, IncludeTrailingPathDelimiter(Root) + SR.Name);
          end;
        until System.SysUtils.FindNext(SR) <> 0;
      finally
        // IMPORTANT: FindClose must be qualified with its unit name!
        // System.SysUtils (search-record close) and Winapi.Windows (find
        // handle close) both export a FindClose, so the bare identifier
        // would be ambiguous and fail to compile.
        System.SysUtils.FindClose(SR);
      end;
    end;

    // Case 3: a folder picked earlier via Browse... survives rescans.
    if (FCustomModelDir <> '') and DirectoryExists(FCustomModelDir) then
      AddModel(FCustomModelDir, FCustomModelDir);

    // Preselect: the custom folder if one was picked and still listed,
    // else the first hit (IndexOf = -1 covers a deleted custom folder).
    if (FCustomModelDir <> '') and
      (FModelPaths.IndexOf(FCustomModelDir) >= 0) then
      cboModels.ItemIndex := FModelPaths.IndexOf(FCustomModelDir)
    else if cboModels.Items.Count > 0 then
      cboModels.ItemIndex := 0;

    // Guide the user instead of presenting an empty combo box. The
    // placeholder is NOT backed by FModelPaths, so SelectedModelPath
    // keeps returning '' for it.
    if cboModels.Items.Count = 0 then
    begin
      cboModels.Items.Add(
        '<no model found in .\vosk\ - unzip one or use Browse...>');
      cboModels.ItemIndex := 0;
    end;
  finally
    cboModels.Items.EndUpdate;
  end;
end;

function TFrmVoskDemo.SelectedModelPath: string;
var
  Idx: Integer;
begin
  // '' when nothing valid is selected (empty list or the placeholder row).
  Result := '';
  Idx := cboModels.ItemIndex;
  if (Idx >= 0) and (Idx < FModelPaths.Count) then
    Result := FModelPaths[Idx];
end;

procedure TFrmVoskDemo.btnBrowseClick(Sender: TObject);
var
  Dlg: TFileOpenDialog;
begin
  // Modern Vista+ folder picker; good enough for a demo (Delphi 12 has no
  // classic folder dialog in the VCL anymore).
  Dlg := TFileOpenDialog.Create(nil);
  try
    Dlg.Title := 'Select an unpacked Vosk model folder';
    Dlg.Options := [fdoPickFolders, fdoPathMustExist];
    if DirectoryExists(FCustomModelDir) then
      Dlg.DefaultFolder := FCustomModelDir
    else
      Dlg.DefaultFolder := ExtractFilePath(ParamStr(0));

    if Dlg.Execute then
    begin
      FCustomModelDir := Dlg.FileName;
      ScanModels;   // re-adds and preselects the custom folder
      UpdateStatus;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TFrmVoskDemo.btnDownloadModelsClick(Sender: TObject);
begin
  // Open the official Vosk model repository in the default browser.
  ShellExecute(Handle, 'open', 'https://alphacephei.com/vosk/models',
    nil, nil, SW_SHOWNORMAL);
end;

// =============================================================================
// Microphone enumeration
// =============================================================================

procedure TFrmVoskDemo.EnumInputDevices;
var
  Count, I: Integer;
  Caps: TWaveInCaps;
begin
  cboDevices.Items.BeginUpdate;
  try
    cboDevices.Items.Clear;

    // Pseudo entry: WAVE_MAPPER lets Windows pick the default recording
    // device (and follow the user's system settings). Stored as ID -1.
    // NativeInt round-trip keeps the cast clean on Win32 AND Win64.
    cboDevices.Items.AddObject('System default (WAVE_MAPPER)',
      TObject(NativeInt(-1)));

    // Real devices: waveInGetDevCaps fills a WAVEINCAPS per device index.
    Count := waveInGetNumDevs;
    for I := 0 to Count - 1 do
      if waveInGetDevCaps(I, @Caps, SizeOf(Caps)) = MMSYSERR_NOERROR then
        // szPname is a null-terminated WCHAR array inside the record.
        cboDevices.Items.AddObject(string(PChar(@Caps.szPname[0])),
          TObject(NativeInt(I)));

    cboDevices.ItemIndex := 0;  // default: system default device
  finally
    cboDevices.Items.EndUpdate;
  end;
end;

function TFrmVoskDemo.SelectedDeviceId: UINT;
var
  Idx: Integer;
begin
  // -1 (= WAVE_MAPPER) for the pseudo entry, otherwise the device index
  // stored in the combo's Objects list by EnumInputDevices.
  Result := UINT(-1);
  Idx := cboDevices.ItemIndex;
  if Idx >= 0 then
    Result := UINT(NativeInt(cboDevices.Items.Objects[Idx]));
end;

procedure TFrmVoskDemo.btnRefreshDevicesClick(Sender: TObject);
begin
  EnumInputDevices;
  UpdateStatus;
end;

// =============================================================================
// Status display
// =============================================================================

procedure TFrmVoskDemo.UpdateStatus;
var
  ModelName, Muted: string;
begin
  // 1. DLL state (class-level helpers of the wrapper unit).
  if VoskLibraryAvailable then
    lblLibStatus.Caption := 'libvosk.dll: loaded (OK)'
  else
    lblLibStatus.Caption := 'libvosk.dll: NOT available - ' +
      VoskLibraryStatus;

  // 2. Recognizer state of the current/last session.
  if FVosk = nil then
  begin
    if FLastVoskError <> '' then
      lblVoskStatus.Caption := 'Recognizer: inactive - ' + FLastVoskError
    else
      lblVoskStatus.Caption := 'Recognizer: not created';
  end
  else if FVosk.Active then
  begin
    ModelName := ExtractFileName(ExcludeTrailingPathDelimiter(FVosk.ModelPath));
    if FVosk.Muted then
      Muted := ', MUTED'
    else
      Muted := '';
    lblVoskStatus.Caption := Format('Recognizer: active - model "%s" (%d Hz%s)',
      [ModelName, FVosk.SampleRate, Muted]);
  end
  else
    lblVoskStatus.Caption := 'Recognizer: inactive - ' + FVosk.LastError;

  // 3. Capture state.
  if FCapturing then
    lblCaptureStatus.Caption := Format(
      'Capture: running - %d Hz, 16-bit, mono, %d ping-pong buffers x %d ms',
      [SAMPLE_RATE, CAPTURE_BUFFER_COUNT, CAPTURE_BUFFER_MS])
  else
    lblCaptureStatus.Caption := 'Capture: stopped';

  // Enable/disable the controls according to the session state.
  btnStart.Enabled := not FCapturing;
  btnStop.Enabled := FCapturing or (FVosk <> nil);
  btnFlush.Enabled := (FVosk <> nil) and FVosk.Active;
  chkMute.Enabled := (FVosk <> nil) and FVosk.Active;
  cboModels.Enabled := not FCapturing;
  btnBrowse.Enabled := not FCapturing;
  cboDevices.Enabled := not FCapturing;
  btnRefreshDevices.Enabled := not FCapturing;
end;

// =============================================================================
// Capture: open device, prime the ping-pong pool, start
// =============================================================================

function TFrmVoskDemo.StartCapture: Boolean;
var
  WaveFmt: TWaveFormatEx;
  Res: MMRESULT;
  I: Integer;
begin
  Result := False;

  if FWaveIn <> 0 then
    Exit;   // already running

  // ---- 1. Create the recognizer for the selected model --------------------
  // The constructor never raises for missing DLL/model - it comes back
  // inactive instead, and LastError explains why.
  FVosk := TYutaniVoskSTT.Create(SelectedModelPath, SAMPLE_RATE,
    VOSK_LOG_ERROR);
  if not FVosk.Active then
  begin
    // Keep the reason visible in the status line after freeing the object.
    FLastVoskError := FVosk.LastError;
    FVosk.Free;
    FVosk := nil;
    MessageDlg('The Vosk recognizer could not be created:' + sLineBreak +
      sLineBreak + '  ' + FLastVoskError + sLineBreak + sLineBreak +
      'Unzip a model into the .\vosk\ folder first (see "Download Vosk ' +
      'Models").', mtError, [mbOK], 0);
    Exit;
  end;

  FVosk.OnPartialResult := VoskPartialResult;
  FVosk.OnFinalResult := VoskFinalResult;
  FVosk.OnError := VoskError;
  FVosk.Muted := chkMute.Checked;   // keep the checkbox state across sessions

  // ---- 2. Open the waveform-input device ---------------------------------
  // Named WaveFmt (not "Format") on purpose: a local named Format would
  // shadow SysUtils.Format, which the error dialogs below rely on.
  FillChar(WaveFmt, SizeOf(WaveFmt), 0);
  WaveFmt.wFormatTag := WAVE_FORMAT_PCM;
  WaveFmt.nChannels := CHANNEL_COUNT;
  WaveFmt.nSamplesPerSec := SAMPLE_RATE;
  WaveFmt.wBitsPerSample := BITS_PER_SAMPLE;
  WaveFmt.nBlockAlign := BLOCK_ALIGN;
  WaveFmt.nAvgBytesPerSec := SAMPLE_RATE * BLOCK_ALIGN;
  WaveFmt.cbSize := 0;   // no format extensions - plain PCM

  Res := waveInOpen(@FWaveIn, SelectedDeviceId, @WaveFmt,
    DWORD_PTR(@WaveInCallback), DWORD_PTR(Self), CALLBACK_FUNCTION);
  if Res <> MMSYSERR_NOERROR then
  begin
    MessageDlg(Format('waveInOpen failed (error %d). Is the format ' +
      'supported by the selected device?', [Res]), mtError, [mbOK], 0);
    FreeAndNil(FVosk);
    Exit;
  end;

  // ---- 3. Prepare and queue all ping-pong buffers -------------------------
  // FillChar resets the dwFlags from any previous session; WHDR_PREPARED
  // must be gone before waveInPrepareHeader accepts a header again.
  for I := 0 to CAPTURE_BUFFER_COUNT - 1 do
    FillChar(FHeaders[I], SizeOf(TWaveHdr), 0);
  for I := 0 to CAPTURE_BUFFER_COUNT - 1 do
  begin
    FHeaders[I].lpData := @FBuffers[I][0];
    FHeaders[I].dwBufferLength := CAPTURE_BUFFER_BYTES;

    Res := waveInPrepareHeader(FWaveIn, @FHeaders[I], SizeOf(TWaveHdr));
    if Res <> MMSYSERR_NOERROR then
    begin
      MessageDlg(Format('waveInPrepareHeader failed (error %d)', [Res]),
        mtError, [mbOK], 0);
      StopCapture;
      Exit;
    end;

    Res := waveInAddBuffer(FWaveIn, @FHeaders[I], SizeOf(TWaveHdr));
    if Res <> MMSYSERR_NOERROR then
    begin
      MessageDlg(Format('waveInAddBuffer failed (error %d)', [Res]),
        mtError, [mbOK], 0);
      StopCapture;
      Exit;
    end;
  end;

  // ---- 4. Go! --------------------------------------------------------------
  Res := waveInStart(FWaveIn);
  if Res <> MMSYSERR_NOERROR then
  begin
    MessageDlg(Format('waveInStart failed (error %d)', [Res]),
      mtError, [mbOK], 0);
    StopCapture;
    Exit;
  end;

  FCapturing := True;
  Result := True;
end;

procedure TFrmVoskDemo.StopCapture;
var
  I: Integer;
  LastErr: string;
begin
  if FWaveIn = 0 then
  begin
    // Nothing captured, but a recognizer from a failed start may exist.
    if FVosk <> nil then
    begin
      FLastVoskError := FVosk.LastError;
      FreeAndNil(FVosk);
    end;
    Exit;
  end;

  // NOTE: the device teardown below deliberately runs WITHOUT holding
  // FSection. waveInReset fires the pending WIM_DATA notifications, and if
  // our callback tried to take the lock while we held it across the reset
  // call, the driver thread, the callback and this thread could wait for
  // each other. Instead the callback drops buffers lock-free once
  // FCapturing is False, and we take the lock only for the recognizer
  // teardown at the end - by then the device is closed and cannot produce
  // new callbacks anymore.
  FCapturing := False;

  // Canonical MMSystem shutdown order: waveInStop halts the input (it only
  // pauses - already queued buffers stay queued), then waveInReset aborts
  // every pending buffer and returns them to us (each marked WHDR_DONE),
  // so the driver no longer touches our headers.
  waveInStop(FWaveIn);
  waveInReset(FWaveIn);

  // Unprepare every header; safe for ones already returned by Reset.
  for I := 0 to CAPTURE_BUFFER_COUNT - 1 do
    if (FHeaders[I].dwFlags and WHDR_PREPARED) <> 0 then
      waveInUnprepareHeader(FWaveIn, @FHeaders[I], SizeOf(TWaveHdr));

  waveInClose(FWaveIn);
  FWaveIn := 0;

  // Now the recognizer: take the section so an in-flight callback that
  // already passed the lockless check finishes its FeedPCM16 before we
  // pull the object away. No new callback can arrive - the device is
  // closed - so once we own the lock, the coast is clear.
  if FVosk <> nil then
  begin
    EnterCriticalSection(FSection);
    try
      // Remember why a session ended inactive BEFORE freeing - LastError
      // must stay visible in the status line afterwards.
      LastErr := FVosk.LastError;
      // Flush a half-spoken utterance so the last words are not lost;
      // OnFinalResult marshals into the main thread via TThread.Queue and
      // the queued runs execute while the message loop keeps pumping.
      FVosk.Flush;
      FreeAndNil(FVosk);   // nils the field BEFORE the lock is released
    finally
      LeaveCriticalSection(FSection);
    end;
    if LastErr <> '' then
      FLastVoskError := LastErr;
  end;
end;

procedure TFrmVoskDemo.HandleWaveData(AHeader: PWaveHdr);
begin
  // Runs on the MMSystem callback thread - no VCL calls in here!

  // Lockless fast exit for the shutdown case: FCapturing is a plain
  // Boolean (atomic read), so a buffer arriving during/after StopCapture
  // is dropped without ever touching the lock. This also keeps us out of
  // the critical section while the main thread is inside waveInReset,
  // which otherwise risks a deadlock (reset waits for the driver thread,
  // the driver thread waits for our lock).
  if AHeader = nil then
    Exit;
  if (not FCapturing) or (FWaveIn = 0) or (FVosk = nil) then
    Exit;

  EnterCriticalSection(FSection);
  try
    // Re-check under the lock: StopCapture may have flipped FCapturing
    // between the fast exit above and here, and it frees FVosk only
    // while holding this section - so once we own it, the state we see
    // is final and stable.
    if (not FCapturing) or (FWaveIn = 0) or (FVosk = nil) then
      Exit;

    // Feed the freshly captured PCM chunk straight into the recognizer.
    // dwBytesRecorded can be smaller than dwBufferLength for the last buffer
    // of a session; Vosk needs the byte count, not the buffer capacity.
    if AHeader.dwBytesRecorded > 0 then
      FVosk.FeedPCM16(AHeader.lpData, AHeader.dwBytesRecorded);

    // Ping-pong: hand the buffer back to the driver for the next 100 ms.
    // waveInAddBuffer may only be called while the device is started.
    waveInAddBuffer(FWaveIn, AHeader, SizeOf(TWaveHdr));
  finally
    LeaveCriticalSection(FSection);
  end;
end;

// =============================================================================
// Vosk events (fire on the capture callback thread!)
// =============================================================================

procedure TFrmVoskDemo.VoskPartialResult(Sender: TObject;
  const AText: string);
begin
  // Capture thread context - marshal into the VCL main thread. TThread.Queue
  // runs the anonymous method when the main message loop is idle, keeps the
  // order of the queued calls, and never blocks the audio thread.
  TThread.Queue(nil,
    procedure
    begin
      // Guard: the form may already be closing when this runs.
      if Application.Terminated or (csDestroying in ComponentState) then
        Exit;
      edtPartial.Text := AText;
    end);
end;

procedure TFrmVoskDemo.VoskFinalResult(Sender: TObject; const AText: string);
begin
  // Capture thread context - marshal into the VCL main thread. Final
  // results arrive once per utterance, so each line is one spoken phrase.
  TThread.Queue(nil,
    procedure
    begin
      if Application.Terminated or (csDestroying in ComponentState) then
        Exit;
      memFinal.Lines.Add(AText);
      // The utterance is complete - clear the live partial display.
      edtPartial.Text := '';
    end);
end;

procedure TFrmVoskDemo.VoskError(Sender: TObject; const AMsg: string);
begin
  // Capture thread context - marshal into the VCL main thread.
  TThread.Queue(nil,
    procedure
    begin
      if Application.Terminated or (csDestroying in ComponentState) then
        Exit;
      memFinal.Lines.Add('[Vosk error] ' + AMsg);
    end);
end;

// =============================================================================
// Control handlers
// =============================================================================

procedure TFrmVoskDemo.btnStartClick(Sender: TObject);
begin
  if SelectedModelPath = '' then
  begin
    MessageDlg('Please select a model first: unzip a Vosk model into the ' +
      '.\vosk\ folder next to the EXE or pick one via Browse...',
      mtWarning, [mbOK], 0);
    Exit;
  end;

  // A model change between two sessions must not leave a stale recognizer
  // behind; StopCapture frees the old instance anyway.
  if StartCapture then
  begin
    edtPartial.Text := '';
    UpdateStatus;
  end;
end;

procedure TFrmVoskDemo.btnStopClick(Sender: TObject);
begin
  StopCapture;
  UpdateStatus;
end;

procedure TFrmVoskDemo.chkMuteClick(Sender: TObject);
begin
  // Muted := True also resets the recognizer, so nothing buffered from
  // before the mute fires as a bogus final result after unmuting.
  if FVosk <> nil then
    FVosk.Muted := chkMute.Checked;
  UpdateStatus;
end;

procedure TFrmVoskDemo.btnFlushClick(Sender: TObject);
begin
  // Force a final result for the half-spoken utterance: fires
  // OnFinalResult (on the calling = main thread, still marshalled via
  // TThread.Queue by our handler) and resets the decoder.
  if FVosk <> nil then
    FVosk.Flush;
end;

end.
