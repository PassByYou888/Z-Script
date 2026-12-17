object _001_PascalScript_Hello_Form: T_001_PascalScript_Hello_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 001 - Hello Host'
  ClientHeight = 701
  ClientWidth = 1160
  Color = clBtnFace
  Constraints.MinHeight = 480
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
  object Output_Memo: TMemo
    Left = 0
    Top = 56
    Width = 1160
    Height = 626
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
  object Source_Splitter: TSplitter
    Left = 440
    Top = 56
    Width = 6
    Height = 626
    AutoSnap = False
    MinSize = 200
    ResizeStyle = rsUpdate
  end
  object Source_Memo: TMemo
    Left = 0
    Top = 56
    Width = 440
    Height = 626
    Align = alLeft
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -16
    Font.Name = 'Consolas'
    Font.Style = []
    ParentFont = False
    ScrollBars = ssBoth
    TabOrder = 1
    WordWrap = False
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 682
    Width = 1160
    Height = 19
    Panels = <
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
    Width = 1160
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 3
    object Run_Button: TButton
      Left = 12
      Top = 10
      Width = 132
      Height = 36
      Caption = 'Run Script (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Reload_Button: TButton
      Left = 152
      Top = 10
      Width = 132
      Height = 36
      Caption = 'Reload File'
      TabOrder = 1
      OnClick = Reload_ButtonClick
    end
    object Auto_Run_Check: TCheckBox
      Left = 300
      Top = 19
      Width = 173
      Height = 21
      Caption = 'Run when opened'
      TabOrder = 2
    end
    object Hint_Label: TLabel
      Left = 560
      Top = 18
      Width = 588
      Height = 21
      Alignment = taRightJustify
      Anchors = [akTop, akRight]
      AutoSize = False
      Caption = 'script file: (none)'
      EllipsisPosition = epPathEllipsis
      ExplicitLeft = 600
    end
  end
  object Auto_Close_Timer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = Auto_Close_TimerTimer
    Left = 40
    Top = 120
  end
end
