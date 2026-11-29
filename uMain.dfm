object FrmVoskDemo: TFrmVoskDemo
  Left = 0
  Top = 0
  Caption = 'Vosk4Delphi - Offline Speech-to-Text Demo (libvosk.dll)'
  ClientHeight = 560
  ClientWidth = 720
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Font.Quality = fqClearType
  Position = poScreenCenter
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  DesignSize = (
    720
    560)
  TextHeight = 15
  object lblPartialCap: TLabel
    Left = 8
    Top = 253
    Width = 146
    Height = 15
    Caption = 'Partial (live while speaking):'
  end
  object lblFinalCap: TLabel
    Left = 8
    Top = 303
    Width = 98
    Height = 15
    Caption = 'Final transcription:'
  end
  object grpModel: TGroupBox
    Left = 8
    Top = 8
    Width = 704
    Height = 73
    Anchors = [akLeft, akTop, akRight]
    Caption = ' Vosk model '
    TabOrder = 0
    ExplicitWidth = 700
    DesignSize = (
      704
      73)
    object lblModels: TLabel
      Left = 12
      Top = 24
      Width = 71
      Height = 15
      Caption = 'Model &folder:'
      FocusControl = cboModels
    end
    object cboModels: TComboBox
      Left = 12
      Top = 42
      Width = 460
      Height = 23
      Style = csDropDownList
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 0
      ExplicitWidth = 456
    end
    object btnBrowse: TButton
      Left = 478
      Top = 41
      Width = 95
      Height = 25
      Anchors = [akTop, akRight]
      Caption = 'Browse...'
      TabOrder = 1
      OnClick = btnBrowseClick
      ExplicitLeft = 474
    end
    object btnDownloadModels: TButton
      Left = 579
      Top = 41
      Width = 115
      Height = 25
      Anchors = [akTop, akRight]
      Caption = 'Download Vosk Models'
      TabOrder = 2
      OnClick = btnDownloadModelsClick
      ExplicitLeft = 575
    end
  end
  object grpDevice: TGroupBox
    Left = 8
    Top = 87
    Width = 704
    Height = 73
    Anchors = [akLeft, akTop, akRight]
    Caption = ' Microphone '
    TabOrder = 1
    ExplicitWidth = 700
    DesignSize = (
      704
      73)
    object lblDevice: TLabel
      Left = 12
      Top = 24
      Width = 68
      Height = 15
      Caption = '&Input device:'
      FocusControl = cboDevices
    end
    object cboDevices: TComboBox
      Left = 12
      Top = 42
      Width = 460
      Height = 23
      Style = csDropDownList
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 0
      ExplicitWidth = 456
    end
    object btnRefreshDevices: TButton
      Left = 478
      Top = 41
      Width = 95
      Height = 25
      Anchors = [akTop, akRight]
      Caption = 'Refresh'
      TabOrder = 1
      OnClick = btnRefreshDevicesClick
      ExplicitLeft = 474
    end
  end
  object grpControl: TGroupBox
    Left = 8
    Top = 166
    Width = 704
    Height = 78
    Anchors = [akLeft, akTop, akRight]
    Caption = ' Recognition '
    TabOrder = 2
    ExplicitWidth = 700
    object lblFormat: TLabel
      Left = 330
      Top = 46
      Width = 238
      Height = 15
      Caption = 'Capture format: 16000 Hz, 16-bit, mono PCM'
    end
    object btnStart: TButton
      Left = 12
      Top = 36
      Width = 100
      Height = 30
      Caption = 'Start Listening'
      TabOrder = 0
      OnClick = btnStartClick
    end
    object btnStop: TButton
      Left = 118
      Top = 36
      Width = 100
      Height = 30
      Caption = 'Stop'
      Enabled = False
      TabOrder = 1
      OnClick = btnStopClick
    end
    object chkMute: TCheckBox
      Left = 234
      Top = 28
      Width = 80
      Height = 17
      Caption = '&Mute'
      Enabled = False
      TabOrder = 2
      OnClick = chkMuteClick
    end
    object btnFlush: TButton
      Left = 234
      Top = 46
      Width = 80
      Height = 25
      Caption = 'Flush'
      Enabled = False
      TabOrder = 3
      OnClick = btnFlushClick
    end
  end
  object edtPartial: TEdit
    Left = 8
    Top = 272
    Width = 704
    Height = 23
    Anchors = [akLeft, akTop, akRight]
    ParentColor = True
    ReadOnly = True
    TabOrder = 3
    ExplicitWidth = 700
  end
  object memFinal: TMemo
    Left = 8
    Top = 322
    Width = 704
    Height = 174
    Anchors = [akLeft, akTop, akRight, akBottom]
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -13
    Font.Name = 'Segoe UI'
    Font.Style = []
    Font.Quality = fqClearType
    ParentFont = False
    ReadOnly = True
    ScrollBars = ssVertical
    TabOrder = 4
    ExplicitWidth = 700
    ExplicitHeight = 173
  end
  object pnlStatus: TPanel
    Left = 8
    Top = 502
    Width = 704
    Height = 50
    Anchors = [akLeft, akRight, akBottom]
    BevelOuter = bvLowered
    TabOrder = 5
    ExplicitTop = 501
    ExplicitWidth = 700
    object lblLibStatus: TLabel
      Left = 10
      Top = 6
      Width = 684
      Height = 15
      AutoSize = False
      Caption = 'libvosk.dll: ?'
      EllipsisPosition = epEndEllipsis
    end
    object lblVoskStatus: TLabel
      Left = 10
      Top = 25
      Width = 440
      Height = 15
      AutoSize = False
      Caption = 'Recognizer: ?'
      EllipsisPosition = epEndEllipsis
    end
    object lblCaptureStatus: TLabel
      Left = 456
      Top = 25
      Width = 238
      Height = 15
      Alignment = taRightJustify
      AutoSize = False
      Caption = 'Capture: ?'
      EllipsisPosition = epEndEllipsis
    end
  end
end
