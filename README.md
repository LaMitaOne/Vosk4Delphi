# Vosk4Delphi
Fast, 100% offline Speech-to-Text (Vosk STT) wrapper for Delphi 11/12/13 (Win64) — threaded PCM streaming, zero-crash delayed DLL loading, and VCL microphone demo.
     
Looking for offline neural Text-to-Speech to pair with Vosk? Check out Delphi-Piper-TTS for a complete offline voice assistant pipeline!    
**[PiperTTS4Delphi Wrapper](https://github.com/LaMitaOne/PiperTTS4Delphi)**        
            
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/LaMitaOne/Vosk4Delphi)    
    
<img height="400" alt="Unbenannt" src="https://github.com/user-attachments/assets/6421332f-2dae-4805-8c33-7c6122a7683d" />
            
## Features

- **100% Offline & Local:** Runs Kaldi/Vosk speech recognition models completely on your CPU without internet or cloud APIs.
- **Non-Blocking Threaded Worker (`Yutani.Audio.Vosk.pas`):** Process 16 kHz / 16-bit mono PCM chunks (`FeedPCM16`) without blocking the UI.
- **Live Partial & Final Transcripts:** Triggers `OnPartialResult` and `OnFinalResult` callbacks in real time.
- **Zero-Crash Delayed DLL Loading:** Uses Delphi `delayed` imports to safely load `libvosk.dll` from a local `vosk\` subfolder.
- **Standalone VCL Microphone Demo Included:** Select a microphone and model folder to test speech recognition out of the box.

## Quick Start

### 1. Download a Vosk Speech Model

Download and extract any speech model (e.g. `vosk-model-small-en-us-0.15` or `vosk-model-small-de-0.15`) into the `vosk\` folder next to the executable:
     
https://alphacephei.com/vosk/models    
     
### 2. Basic Delphi Usage

```pascal
uses
  Yutani.Audio.Vosk;

var
  Vosk: TYutaniVoskSTT;
begin
  Vosk := TYutaniVoskSTT.Create;
  Vosk.OnPartialResult := HandlePartial;
  Vosk.OnFinalResult := HandleFinal;

  if Vosk.SetupVoskModel('vosk\vosk-model-small-en-us-0.15', 16000) then
  begin
    // Feed PCM16 audio buffers here: Vosk.FeedPCM16(...)
  end;
end;
```
*(See `uMain.pas` and `VoskSttDemo.dpr` in the repository for the full VCL implementation.)*
   
## Repository Structure    
   
- `Yutani.Audio.Vosk.pas`: Main threaded Delphi Vosk STT wrapper.
- `VoskSttDemo.dpr` / `uMain.pas`: Standalone VCL microphone demo project.
- `Win64\Debug\`: Precompiled Win64 demo executable and required Vosk DLLs.
     
## License     
      
- **`Yutani.Audio.Vosk` & Demo:** MIT License     
- **Vosk API:** Apache-2.0 License https://github.com/alphacep/vosk-api     
     
**Compiled Win64 EXE, DLLs, and sample project included.**

Part of Yutani C.H.A.O.S. https://github.com/LaMitaOne/Yutani.CHAOS    
