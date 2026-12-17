object _017_PascalScript_Native_Form: T_017_PascalScript_Native_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 017 - Native Bridge'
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
      Width = 190
      Height = 32
      Caption = 'Run script (F5)'
      TabOrder = 0
      OnClick = Run_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 214
      Top = 20
      Width = 1010
      Height = 21
      Caption = 'Host functions are resolved by name and marshalled through TZPSValue; scripts call them without declarations'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 779
    Width = 1240
    Height = 21
    Panels = <
      item
        Width = 420
      end
      item
        Width = 420
      end
      item
        Width = 300
      end>
    SimplePanel = False
  end
  object Registry_Group: TGroupBox
    Left = 0
    Top = 56
    Width = 500
    Height = 723
    Align = alLeft
    Caption = ' native registry '
    TabOrder = 2
    object Registry_View: TListView
      Left = 2
      Top = 23
      Width = 496
      Height = 698
      Align = alClient
      Columns = <
        item
          Caption = 'function'
          Width = 150
        end
        item
          Caption = 'params'
          Width = 190
        end
        item
          Caption = 'returns'
          Width = 70
        end
        item
          Caption = 'calls'
          Width = 60
        end>
      ReadOnly = True
      RowSelect = True
      TabOrder = 0
    end
  end
  object Split_Left: TSplitter
    Left = 500
    Top = 56
    Width = 6
    Height = 723
    Align = alLeft
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Work_Panel: TPanel
    Left = 506
    Top = 56
    Width = 734
    Height = 723
    Align = alClient
    BevelOuter = bvNone
    TabOrder = 4
    object Output_Group: TGroupBox
      Left = 0
      Top = 470
      Width = 734
      Height = 253
      Align = alBottom
      Caption = ' script output '
      TabOrder = 0
      object Output_Memo: TMemo
        Left = 2
        Top = 23
        Width = 730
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
      Width = 734
      Height = 6
      Align = alBottom
      Beveled = True
      Color = clBtnShadow
      ParentColor = False
    end
    object Source_Group: TGroupBox
      Left = 0
      Top = 0
      Width = 734
      Height = 464
      Align = alClient
      Caption = ' script source '
      TabOrder = 2
      object Source_Memo: TMemo
        Left = 2
        Top = 23
        Width = 730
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
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
