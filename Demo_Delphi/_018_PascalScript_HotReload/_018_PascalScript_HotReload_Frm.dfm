object _018_PascalScript_HotReload_Form: T_018_PascalScript_HotReload_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 018 - Hot Reload'
  ClientHeight = 800
  ClientWidth = 1240
  Color = clBtnFace
  Constraints.MinHeight = 640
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
    object Run_Button: TButton
      Left = 8
      Top = 12
      Width = 180
      Height = 32
      Caption = 'Run file (F5)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Revise_Button: TButton
      Left = 198
      Top = 12
      Width = 260
      Height = 32
      Caption = 'Rewrite file (F7)'
      TabOrder = 1
      OnClick = Revise_ButtonClick
    end
    object Watch_Check: TCheckBox
      Left = 472
      Top = 17
      Width = 220
      Height = 24
      Caption = 'watch the file'
      Checked = True
      State = cbChecked
      TabOrder = 2
      OnClick = Watch_CheckClick
    end
    object Hint_Label: TLabel
      Left = 700
      Top = 20
      Width = 520
      Height = 21
      Caption = 'The timer notices the new timestamp and reloads automatically'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 779
    Width = 1240
    Height = 21
    Panels = <
      item
        Width = 430
      end
      item
        Width = 420
      end
      item
        Width = 300
      end>
    SimplePanel = False
  end
  object Versions_Group: TGroupBox
    Left = 0
    Top = 56
    Width = 480
    Height = 723
    Align = alLeft
    Caption = ' reload history '
    TabOrder = 2
    object Versions_View: TListView
      Left = 2
      Top = 23
      Width = 476
      Height = 698
      Align = alClient
      Columns = <
        item
          Caption = 'version'
          Width = 80
        end
        item
          Caption = 'reason'
          Width = 110
        end
        item
          Caption = 'bytes'
          Width = 70
        end
        item
          Caption = 'ms'
          Width = 70
        end
        item
          Caption = 'status'
          Width = 120
        end>
      ReadOnly = True
      RowSelect = True
      TabOrder = 0
    end
  end
  object Split_Left: TSplitter
    Left = 480
    Top = 56
    Width = 6
    Height = 723
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Work_Panel: TPanel
    Left = 486
    Top = 56
    Width = 754
    Height = 723
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 4
    object Output_Group: TGroupBox
      Left = 0
      Top = 470
      Width = 754
      Height = 253
      Align = alBottom
      Caption = ' current output '
      TabOrder = 0
      object Output_Memo: TMemo
        Left = 2
        Top = 23
        Width = 750
        Height = 228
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
      Top = 464
      Width = 754
      Height = 6
      Align = alBottom
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Source_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 754
      Height = 464
      Align = alClient
      Caption = ' file on disk '
      TabOrder = 2
      object Source_Memo: TMemo
        Left = 2
        Top = 23
        Width = 750
        Height = 439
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
    Interval = 300
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
