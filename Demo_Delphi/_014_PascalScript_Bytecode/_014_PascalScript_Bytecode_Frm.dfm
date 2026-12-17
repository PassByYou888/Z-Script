object _014_PascalScript_Bytecode_Form: T_014_PascalScript_Bytecode_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 014 - Bytecode Inspector'
  ClientHeight = 780
  ClientWidth = 1240
  Color = clBtnFace
  Constraints.MinHeight = 620
  Constraints.MinWidth = 1000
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
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 21
  object Tool_Panel: TPanel
    Left = 0
    Top = 0
    Width = 1240
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Compile_Button: TButton
      Left = 8
      Top = 12
      Width = 150
      Height = 32
      Caption = 'Compile (F7)'
      TabOrder = 0
      OnClick = Compile_ButtonClick
    end
    object Compare_Button: TButton
      Left = 168
      Top = 12
      Width = 210
      Height = 32
      Caption = 'Compare backends (F5)'
      TabOrder = 1
      OnClick = Compare_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 394
      Top = 20
      Width = 800
      Height = 21
      Caption = 'Pick a code block on the left; the pane on the right is its instruction dump'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 759
    Width = 1240
    Height = 21
    Panels = <
      item
        Width = 430
      end
      item
        Width = 390
      end
      item
        Width = 160
      end>
    SimplePanel = False
  end
  object Left_Panel: TPanel
    Left = 0
    Top = 56
    Width = 380
    Height = 703
    Align = alLeft
    BevelOuter = bvNone
    TabOrder = 2
    object Info_Group: TGroupBox
      Left = 0
      Top = 463
      Width = 380
      Height = 240
      Align = alBottom
      Caption = ' compile + run stats '
      TabOrder = 0
      object Info_Memo: TMemo
        Left = 2
        Top = 23
        Width = 376
        Height = 215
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
    object Codes_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 380
      Height = 463
      Align = alClient
      Caption = ' code blocks '
      TabOrder = 1
      object Codes_List: TListBox
        Left = 2
        Top = 23
        Width = 376
        Height = 438
        Align = alClient
        Font.Charset = DEFAULT_CHARSET
        Font.Color = clWindowText
        Font.Height = -16
        Font.Name = 'Consolas'
        Font.Style = []
        ItemHeight = 21
        ParentFont = False
        TabOrder = 0
        OnClick = Codes_ListClick
      end
    end
  end
  object Split_Left: TSplitter
    Left = 380
    Top = 56
    Width = 6
    Height = 703
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Work_Panel: TPanel
    Left = 386
    Top = 56
    Width = 854
    Height = 703
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 4
    object Source_Group: TGroupBox
      Left = 0
      Top = 493
      Width = 854
      Height = 210
      Align = alBottom
      Caption = ' entry script '
      TabOrder = 0
      object Source_Memo: TMemo
        Left = 2
        Top = 23
        Width = 850
        Height = 185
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
    object Split_Out: TSplitter
      Left = 0
      Top = 487
      Width = 854
      Height = 6
      Align = alBottom
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Dump_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 854
      Height = 487
      Align = alClient
      Caption = ' instruction dump '
      TabOrder = 2
      object Dump_Memo: TMemo
        Left = 2
        Top = 23
        Width = 850
        Height = 462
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
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
