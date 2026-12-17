object ShimGenBatchDelphiForm: TShimGenBatchDelphiForm
  Left = 200
  Top = 90
  Caption = 'ShimGen batch - Delphi/VCL'
  ClientHeight = 900
  ClientWidth = 1160
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  TextHeight = 21
  object PanelFields: TPanel
    Left = 0
    Top = 0
    Width = 1160
    Height = 440
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object LabelInput: TLabel
      Left = 8
      Top = 15
      Width = 132
      Height = 21
      Caption = 'Source files (0)'
    end
    object LabelInputHint: TLabel
      Left = 148
      Top = 166
      Width = 856
      Height = 21
      Caption = '*.pas, *.pp and *.inc; an .inc is wrapped through the unit that includes it.'
    end
    object LabelRoots: TLabel
      Left = 8
      Top = 207
      Width = 118
      Height = 21
      Caption = 'Library roots'
    end
    object LabelOut: TLabel
      Left = 8
      Top = 249
      Width = 128
      Height = 21
      Caption = 'Output folder'
    end
    object LabelPrefix: TLabel
      Left = 8
      Top = 291
      Width = 104
      Height = 21
      Caption = 'Unit prefix'
    end
    object LabelCombine: TLabel
      Left = 408
      Top = 291
      Width = 140
      Height = 21
      Caption = 'Aggregate unit'
    end
    object LabelPhase: TLabel
      Left = 560
      Top = 372
      Width = 444
      Height = 21
      Anchors = [akLeft, akTop, akRight]
      AutoSize = False
      Caption = 'idle'
    end
    object ListInput: TListBox
      Left = 148
      Top = 8
      Width = 856
      Height = 150
      Anchors = [akLeft, akTop, akRight]
      IntegralHeight = False
      MultiSelect = True
      TabOrder = 0
    end
    object EditRoots: TEdit
      Left = 148
      Top = 200
      Width = 856
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 1
      TextHint = 'System library roots used to resolve uses; ; separated'
    end
    object EditOut: TEdit
      Left = 148
      Top = 242
      Width = 856
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 2
    end
    object EditPrefix: TEdit
      Left = 148
      Top = 284
      Width = 240
      Height = 30
      TabOrder = 3
      Text = 'Z.PascalScript.'
    end
    object EditCombine: TEdit
      Left = 560
      Top = 284
      Width = 444
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 4
      TextHint = 'Optional unit that uses every wrapper; empty = none'
    end
    object BtnInputFile: TButton
      Left = 1012
      Top = 8
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Add files...'
      TabOrder = 5
      OnClick = BtnInputFileClick
    end
    object BtnInputDir: TButton
      Left = 1012
      Top = 42
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Add folder...'
      TabOrder = 6
      OnClick = BtnInputDirClick
    end
    object BtnInputRemove: TButton
      Left = 1012
      Top = 76
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Remove'
      TabOrder = 7
      OnClick = BtnInputRemoveClick
    end
    object BtnInputClear: TButton
      Left = 1012
      Top = 110
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Clear'
      TabOrder = 8
      OnClick = BtnInputClearClick
    end
    object BtnRoots: TButton
      Left = 1012
      Top = 200
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Add root...'
      TabOrder = 9
      OnClick = BtnRootsClick
    end
    object BtnOut: TButton
      Left = 1012
      Top = 242
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Browse...'
      TabOrder = 10
      OnClick = BtnOutClick
    end
    object CheckRecurse: TCheckBox
      Left = 8
      Top = 326
      Width = 240
      Height = 28
      Caption = 'Walk sub-folders'
      TabOrder = 11
    end
    object CheckRuntime: TCheckBox
      Left = 260
      Top = 326
      Width = 380
      Height = 28
      Caption = 'Append compiler source roots'
      TabOrder = 12
    end
    object CheckOverwrite: TCheckBox
      Left = 650
      Top = 326
      Width = 340
      Height = 28
      Caption = 'Overwrite existing wrappers'
      TabOrder = 13
    end
    object BtnStart: TButton
      Left = 148
      Top = 364
      Width = 240
      Height = 38
      Caption = 'Analyze && generate'
      Default = True
      TabOrder = 14
      OnClick = BtnStartClick
    end
    object BtnCancel: TButton
      Left = 400
      Top = 364
      Width = 140
      Height = 38
      Caption = 'Cancel'
      Enabled = False
      TabOrder = 15
      OnClick = BtnCancelClick
    end
    object ProgressBusy: TProgressBar
      Left = 8
      Top = 412
      Width = 1144
      Height = 16
      Anchors = [akLeft, akTop, akRight]
      Max = 100
      Style = pbstMarquee
      TabOrder = 16
      Visible = False
    end
  end
  object MemoLog: TMemo
    Left = 0
    Top = 720
    Width = 1160
    Height = 180
    Align = alBottom
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -16
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ReadOnly = True
    ScrollBars = ssBoth
    TabOrder = 1
    WordWrap = False
  end
  object SplitterLog: TSplitter
    Left = 0
    Top = 714
    Width = 1160
    Height = 6
    Cursor = crVSplit
    Align = alBottom
  end
  object MemoReport: TMemo
    Left = 0
    Top = 440
    Width = 1160
    Height = 274
    Align = alClient
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -16
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ReadOnly = True
    ScrollBars = ssBoth
    TabOrder = 2
    WordWrap = False
  end
  object TimerStatus: TTimer
    Interval = 50
    OnTimer = TimerStatusTimer
    Left = 1080
    Top = 320
  end
end