object _003_PascalScript_HostBridge_Form: T_003_PascalScript_HostBridge_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 003 - Host Bridge'
  ClientHeight = 700
  ClientWidth = 1180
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
  object Source_Memo: TMemo
    Left = 0
    Top = 56
    Width = 704
    Height = 625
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
  end
  object Source_Splitter: TSplitter
    Left = 704
    Top = 56
    Width = 6
    Height = 625
    Align = alRight
    AutoSnap = False
    MinSize = 320
  end
  object Right_Panel: TPanel
    Left = 710
    Top = 56
    Width = 470
    Height = 625
    Align = alRight
    BevelOuter = bvNone
    TabOrder = 2
    object Calls_Label: TLabel
      Left = 0
      Top = 216
      Width = 470
      Height = 24
      Align = alTop
      Caption = '  script -> host calls (live trace)'
      Layout = tlCenter
    end
    object Calls_Memo: TMemo
      Left = 0
      Top = 240
      Width = 470
      Height = 385
      Align = alClient
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -13
      Font.Name = 'Consolas'
      Font.Style = []
      ParentFont = False
      ReadOnly = True
      ScrollBars = ssBoth
      TabOrder = 0
      WordWrap = False
    end
    object State_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 470
      Height = 216
      Align = alTop
      Caption = ' Host object state '
      TabOrder = 1
      object Name_Cap: TLabel
        Left = 16
        Top = 32
        Width = 44
        Height = 21
        Caption = 'Name'
      end
      object Name_Val: TLabel
        Left = 110
        Top = 32
        Width = 340
        Height = 21
        AutoSize = False
        Caption = '(none)'
        EllipsisPosition = epPathEllipsis
      end
      object Value_Cap: TLabel
        Left = 16
        Top = 64
        Width = 44
        Height = 21
        Caption = 'Value'
      end
      object Value_Val: TLabel
        Left = 110
        Top = 64
        Width = 340
        Height = 21
        Caption = '0'
      end
      object Note_Cap: TLabel
        Left = 16
        Top = 96
        Width = 44
        Height = 21
        Caption = 'Note'
      end
      object Note_Val: TLabel
        Left = 110
        Top = 96
        Width = 340
        Height = 21
        AutoSize = False
        Caption = '(empty)'
        EllipsisPosition = epPathEllipsis
      end
      object Calls_Cap: TLabel
        Left = 16
        Top = 128
        Width = 72
        Height = 21
        Caption = 'CallCount'
      end
      object Calls_Val: TLabel
        Left = 110
        Top = 128
        Width = 340
        Height = 21
        Caption = '0'
      end
      object State_Hint: TLabel
        Left = 16
        Top = 168
        Width = 434
        Height = 21
        Caption = 'state is pushed by the host object, not polled by the form'
      end
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 681
    Width = 1180
    Height = 19
    Panels = <
      item
        Width = 620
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
    Width = 1180
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 5
    object Run_Button: TButton
      Left = 12
      Top = 10
      Width = 152
      Height = 36
      Caption = 'Run Script (F9)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Clear_Button: TButton
      Left = 172
      Top = 10
      Width = 120
      Height = 36
      Caption = 'Clear Trace'
      TabOrder = 1
      OnClick = Clear_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 620
      Top = 18
      Width = 548
      Height = 21
      Alignment = taRightJustify
      Anchors = [akTop, akRight]
      AutoSize = False
      Caption = 'script creates TCalcHost, host pushes state into this window'
      ExplicitLeft = 660
    end
  end
  object Auto_Close_Timer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = Auto_Close_TimerTimer
    Left = 48
    Top = 160
  end
end
