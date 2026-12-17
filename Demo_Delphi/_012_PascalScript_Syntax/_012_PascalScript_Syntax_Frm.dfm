object _012_PascalScript_Syntax_Form: T_012_PascalScript_Syntax_Form
  Left = 0
  Top = 0
  Caption = 'PascalScript 012 - Syntax Bench'
  ClientHeight = 760
  ClientWidth = 1200
  Color = clBtnFace
  Constraints.MinHeight = 600
  Constraints.MinWidth = 960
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
    Width = 1200
    Height = 56
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object Check_Button: TButton
      Left = 8
      Top = 12
      Width = 140
      Height = 32
      Caption = 'Check now (F9)'
      TabOrder = 0
      OnClick = Check_ButtonClick
    end
    object Run_Button: TButton
      Left = 158
      Top = 12
      Width = 110
      Height = 32
      Caption = 'Run (F5)'
      TabOrder = 1
      OnClick = Run_ButtonClick
    end
    object Reset_Button: TButton
      Left = 278
      Top = 12
      Width = 170
      Height = 32
      Caption = 'Reload sample (F7)'
      TabOrder = 2
      OnClick = Reset_ButtonClick
    end
    object Hint_Label: TLabel
      Left = 466
      Top = 20
      Width = 700
      Height = 21
      Caption = 'Typing re-check after 400 ms idle; double-click an issue to jump to it'
    end
  end
  object Status_Bar: TStatusBar
    Left = 0
    Top = 739
    Width = 1200
    Height = 21
    Panels = <
      item
        Width = 430
      end
      item
        Width = 330
      end
      item
        Width = 140
      end>
    SimplePanel = False
  end
  object Output_Group: TGroupBox
    Left = 0
    Top = 573
    Width = 1200
    Height = 160
    Align = alBottom
    Caption = ' run output '
    TabOrder = 1
    object Output_Memo: TMemo
      Left = 2
      Top = 23
      Width = 1196
      Height = 135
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
    Top = 567
    Width = 1200
    Height = 6
    Align = alBottom
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Issues_Group: TGroupBox
    Left = 0
    Top = 371
    Width = 1200
    Height = 190
    Align = alBottom
    Caption = ' syntax issues '
    TabOrder = 3
    object Issues_View: TListView
      Left = 2
      Top = 23
      Width = 1196
      Height = 165
      Align = alClient
      Columns = <
        item
          Caption = '#'
          Width = 46
        end
        item
          Caption = 'line'
          Width = 70
        end
        item
          Caption = 'col'
          Width = 70
        end
        item
          Caption = 'fatal'
          Width = 70
        end
        item
          Caption = 'message'
          Width = 900
        end>
      ReadOnly = True
      RowSelect = True
      TabOrder = 0
      OnDblClick = Issues_ViewDblClick
    end
  end
  object Split_Iss: TSplitter
    Left = 0
    Top = 365
    Width = 1200
    Height = 6
    Align = alBottom
    Beveled = True
    Color = clBtnShadow
    ParentColor = False
  end
  object Source_Group: TGroupBox
    Left = 0
    Top = 56
    Width = 1200
    Height = 309
    Align = alClient
    Caption = ' source '
    TabOrder = 5
    object Source_Memo: TMemo
      Left = 2
      Top = 23
      Width = 1196
      Height = 284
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
    end
  end
  object Ui_Timer: TTimer
    Interval = 40
    OnTimer = Ui_TimerTimer
    Left = 24
    Top = 640
  end
end
