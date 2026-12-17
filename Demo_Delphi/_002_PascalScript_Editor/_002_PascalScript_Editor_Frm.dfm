object _002_PascalScript_Editor_Form: T_002_PascalScript_Editor_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 002 - Script Editor'
  ClientHeight = 780
  ClientWidth = 1200
  Color = clBtnFace
  Constraints.MinHeight = 520
  Constraints.MinWidth = 900
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -16
  Font.Name = 'Segoe UI'
  Font.Style = []
  KeyPreview = True
  OldCreateOrder = False
  Position = poScreenCenter
  OnClose = FormClose
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  OnKeyDown = FormKeyDown
  PixelsPerInch = 96
  TextHeight = 21
  object Source_Memo: TMemo
    Left = 0
    Top = 56
    Width = 1200
    Height = 486
    Align = alClient
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -16
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ScrollBars = ssBoth
    TabOrder = 0
    WordWrap = False
    OnChange = Source_MemoChange
    OnClick = Source_MemoClick
    OnKeyUp = Source_MemoKeyUp
  end
  object Bottom_Splitter: TSplitter
    Left = 0
    Top = 542
    Width = 1200
    Height = 6
    Align = alBottom
    AutoSnap = False
    MinSize = 120
    ResizeStyle = rsUpdate
  end
  object Page_Panel: TPageControl
    Left = 0
    Top = 548
    Width = 1200
    Height = 213
    ActivePage = Output_Tab
    Align = alBottom
    TabOrder = 2
    object Output_Tab: TTabSheet
      Caption = 'Output'
      object Output_Memo: TMemo
        Left = 0
        Top = 0
        Width = 1192
        Height = 179
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        ReadOnly = True
        ScrollBars = ssBoth
        TabOrder = 0
        WordWrap = False
      end
    end
    object Diagnostics_Tab: TTabSheet
      Caption = 'Diagnostics'
      object Diag_Memo: TMemo
        Left = 0
        Top = 0
        Width = 1192
        Height = 179
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ParentFont = False
        ReadOnly = True
        ScrollBars = ssBoth
        TabOrder = 0
        WordWrap = False
      end
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 761
    Width = 1200
    Height = 19
    Panels = <
      item
        Width = 150
      end
      item
        Width = 560
      end
      item
        Width = 260
      end
      item
        Width = 120
      end>
    SimplePanel = False
  end
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1200
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 4
    object New_Button: TButton
      Left = 12
      Top = 10
      Width = 80
      Height = 36
      Caption = 'New'
      TabOrder = 0
      OnClick = New_ButtonClick
    end
    object Open_Button: TButton
      Left = 100
      Top = 10
      Width = 88
      Height = 36
      Caption = 'Open'
      TabOrder = 1
      OnClick = Open_ButtonClick
    end
    object Save_Button: TButton
      Left = 196
      Top = 10
      Width = 84
      Height = 36
      Caption = 'Save'
      TabOrder = 2
      OnClick = Save_ButtonClick
    end
    object Check_Button: TButton
      Left = 288
      Top = 10
      Width = 136
      Height = 36
      Caption = 'Check (F5)'
      TabOrder = 3
      OnClick = Check_ButtonClick
    end
    object Run_Button: TButton
      Left = 432
      Top = 10
      Width = 152
      Height = 36
      Caption = 'Run Script (F9)'
      TabOrder = 4
      OnClick = Run_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 640
      Top = 18
      Width = 548
      Height = 21
      Alignment = taRightJustify
      Anchors = [akTop, akRight]
      AutoSize = False
      Caption = 'F5 check   F9 run   Ctrl+S save'
      ExplicitLeft = 680
    end
  end
  object Open_Dialog: TOpenDialog
    Filter = 'Pascal script (*.pas;*.script)|*.pas;*.script|All files (*.*)|*.*'
    Options = [ofHideReadOnly, ofFileMustExist, ofEnableSizing]
    Left = 48
    Top = 160
  end
  object Auto_Close_Timer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = Auto_Close_TimerTimer
    Left = 48
    Top = 216
  end
end
