object ShimGenDelphiForm: TShimGenDelphiForm
  Left = 200
  Top = 100
  Caption = 'ZPascalScript_Shim_gen - Delphi/VCL'
  ClientHeight = 820
  ClientWidth = 1160
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  Position = poScreenCenter
  object PanelFields: TPanel
    Left = 0
    Top = 0
    Width = 1160
    Height = 308
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object LabelClass: TLabel
      Left = 8
      Top = 57
      Width = 88
      Height = 21
      Caption = 'Class name'
    end
    object EditClass: TEdit
      Left = 140
      Top = 50
      Width = 864
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 2
      TextHint = 'e.g. TForm; Unit.Class and comma separated targets are accepted'
    end
    object LabelSearch: TLabel
      Left = 8
      Top = 99
      Width = 94
      Height = 21
      Caption = 'Search path'
    end
    object EditSearchPaths: TEdit
      Left = 140
      Top = 92
      Width = 864
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 3
      TextHint = 'Semicolon separated source roots; empty = compiler default'
    end
    object BtnBrowseSearch: TButton
      Left = 1012
      Top = 92
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Add folder...'
      TabOrder = 4
      OnClick = BtnBrowseSearchClick
    end
    object LabelSource: TLabel
      Left = 8
      Top = 15
      Width = 96
      Height = 21
      Caption = 'Source unit'
    end
    object EditSource: TEdit
      Left = 140
      Top = 8
      Width = 864
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 0
      TextHint = 'Optional; selecting a file clears the class and uses the file flow'
    end
    object BtnBrowseSource: TButton
      Left = 1012
      Top = 8
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Browse...'
      TabOrder = 1
      OnClick = BtnBrowseSourceClick
    end
    object LabelBaseUnit: TLabel
      Left = 8
      Top = 141
      Width = 84
      Height = 21
      Caption = 'Base unit'
    end
    object EditBaseUnit: TEdit
      Left = 140
      Top = 134
      Width = 360
      Height = 30
      TabOrder = 5
    end
    object LabelGenUnit: TLabel
      Left = 516
      Top = 141
      Width = 116
      Height = 21
      Caption = 'Wrapper unit'
    end
    object EditGenUnit: TEdit
      Left = 640
      Top = 134
      Width = 512
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 6
    end
    object LabelOutput: TLabel
      Left = 8
      Top = 183
      Width = 88
      Height = 21
      Caption = 'Output file'
    end
    object EditOutput: TEdit
      Left = 140
      Top = 176
      Width = 864
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 7
    end
    object BtnBrowseOutput: TButton
      Left = 1012
      Top = 176
      Width = 140
      Height = 30
      Anchors = [akTop, akRight]
      Caption = 'Save as...'
      TabOrder = 8
      OnClick = BtnBrowseOutputClick
    end
    object LabelImports: TLabel
      Left = 8
      Top = 225
      Width = 124
      Height = 21
      Caption = 'Import classes'
    end
    object EditImports: TEdit
      Left = 140
      Top = 218
      Width = 864
      Height = 30
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 9
      TextHint = 'Comma separated, e.g. TFoo,TBar; empty scans every class'
    end
    object BtnBatch: TButton
      Left = 140
      Top = 260
      Width = 180
      Height = 38
      Caption = 'Batch...'
      TabOrder = 10
      OnClick = BtnBatchClick
    end
    object BtnGenerate: TButton
      Left = 332
      Top = 260
      Width = 180
      Height = 38
      Caption = 'Generate'
      Default = True
      TabOrder = 11
      OnClick = BtnGenerateClick
    end
  end
  object MemoLog: TMemo
    Left = 0
    Top = 630
    Width = 1160
    Height = 190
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
    Top = 624
    Width = 1160
    Height = 6
    Align = alBottom
    Cursor = crVSplit
    ExplicitTop = 624
  end
  object MemoPreview: TMemo
    Left = 0
    Top = 308
    Width = 1160
    Height = 316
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
  object PanelTools: TPanel
    Left = 0
    Top = 0
    Width = 1160
    Height = 138
    Align = alTop
    BevelOuter = bvNone
    Caption = ''
    TabOrder = 3
    object BtnDetect: TButton
      Left = 8
      Top = 8
      Width = 180
      Height = 30
      Caption = 'Detect toolchains'
      TabOrder = 0
      OnClick = BtnDetectClick
    end
    object BtnApplyPaths: TButton
      Left = 196
      Top = 8
      Width = 190
      Height = 30
      Caption = 'Use source roots'
      TabOrder = 1
      OnClick = BtnApplyPathsClick
    end
    object BtnCancel: TButton
      Left = 394
      Top = 8
      Width = 110
      Height = 30
      Caption = 'Cancel'
      Enabled = False
      TabOrder = 2
      OnClick = BtnCancelClick
    end
    object LabelPhase: TLabel
      Left = 516
      Top = 13
      Width = 636
      Height = 21
      Anchors = [akLeft, akTop, akRight]
      AutoSize = False
      Caption = 'idle'
    end
    object ListTools: TListBox
      Left = 8
      Top = 46
      Width = 1144
      Height = 64
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 3
    end
    object ProgressBusy: TProgressBar
      Left = 8
      Top = 116
      Width = 1144
      Height = 16
      Anchors = [akLeft, akTop, akRight]
      Max = 100
      Style = pbstMarquee
      TabOrder = 4
      Visible = False
    end
  end
  object TimerStatus: TTimer
    Interval = 50
    OnTimer = TimerStatusTimer
    Left = 880
    Top = 248
  end
end